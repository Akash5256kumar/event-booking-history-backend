import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../constants/app_config.dart';
import '../network/booking_api.dart';

class PushRegistration {
  PushRegistration(this.api, this.openRoute, this.foregroundMessage);

  final BookingApi api;
  final void Function(String) openRoute;
  final void Function(String) foregroundMessage;

  StreamSubscription<String>? _tokens;
  StreamSubscription<RemoteMessage>? _opened;
  StreamSubscription<RemoteMessage>? _received;
  Future<void>? _initialization;
  AppLifecycleListener? _lifecycle;
  bool _checkingToken = false;
  bool _hasPermission = false;
  String? _registeredToken;
  int _generation = 0;

  Future<void> start() async {
    if (!AppConfig.firebaseEnabled ||
        kIsWeb ||
        ![
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform)) {
      return;
    }
    stop();
    final generation = _generation;
    try {
      await (_initialization ??= _initialize());
    } catch (_) {
      if (generation == _generation) {
        _initialization = null;
        debugPrint('Firebase push configuration is unavailable.');
      }
      return;
    }
    if (generation != _generation) return;

    try {
      final messaging = FirebaseMessaging.instance;
      final permission = await messaging.requestPermission();
      if (generation != _generation) return;
      _hasPermission = _canNotify(permission);

      _opened = FirebaseMessaging.onMessageOpenedApp.listen(_open);
      _received = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title;
        if (title != null && generation == _generation) {
          foregroundMessage(title);
        }
      });
      _tokens = messaging.onTokenRefresh.listen(
        (token) => unawaited(_register(token, generation)),
        onError: (Object _) => debugPrint('Firebase token refresh failed.'),
      );
      _lifecycle = AppLifecycleListener(
        onResume: () =>
            unawaited(_registerCurrentDevice(messaging, generation)),
      );
      final initial = await messaging.getInitialMessage();
      if (initial != null && generation == _generation) _open(initial);
      if (_hasPermission) {
        await _registerCurrentDevice(messaging, generation);
      }
    } catch (_) {
      debugPrint('Firebase push registration could not be started.');
    }
  }

  bool _canNotify(NotificationSettings settings) =>
      settings.authorizationStatus == AuthorizationStatus.authorized ||
      settings.authorizationStatus == AuthorizationStatus.provisional;

  Future<void> _registerCurrentDevice(
    FirebaseMessaging messaging,
    int generation,
  ) async {
    if (generation != _generation || _checkingToken) return;
    _checkingToken = true;
    try {
      final permission = await messaging.getNotificationSettings();
      if (generation != _generation) return;
      _hasPermission = _canNotify(permission);
      if (!_hasPermission) return;

      // iOS delivers the APNs token asynchronously after permission is granted.
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (var attempt = 0; attempt < 10; attempt++) {
          if (generation != _generation) return;
          if (await messaging.getAPNSToken() != null) break;
          if (attempt == 9) return;
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }

      if (generation != _generation) return;
      final token = await messaging.getToken();
      if (token != null) await _register(token, generation);
    } catch (_) {
      debugPrint('The notification token could not be refreshed.');
    } finally {
      if (generation == _generation) _checkingToken = false;
    }
  }

  Future<void> _initialize() async {
    if (Firebase.apps.isNotEmpty) return;
    await Firebase.initializeApp(
      options: AppConfig.hasFirebaseOptions
          ? FirebaseOptions(
              apiKey: AppConfig.firebaseApiKey,
              appId: AppConfig.firebaseAppId,
              messagingSenderId: AppConfig.firebaseMessagingSenderId,
              projectId: AppConfig.firebaseProjectId,
              iosBundleId: AppConfig.firebaseIosBundleId.isEmpty
                  ? null
                  : AppConfig.firebaseIosBundleId,
            )
          : null,
    );
  }

  Future<void> _register(String token, int generation) async {
    if (generation != _generation ||
        !_hasPermission ||
        token == _registeredToken) {
      return;
    }
    try {
      await api.registerPushToken(
        token,
        defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      );
      if (generation == _generation) _registeredToken = token;
    } catch (_) {
      if (generation == _generation) {
        foregroundMessage('Could not register this device for notifications.');
      }
    }
  }

  void _open(RemoteMessage message) {
    final path = message.data['route'];
    if (path is String) openRoute(path);
  }

  void stop() {
    _generation++;
    _lifecycle?.dispose();
    _lifecycle = null;
    _checkingToken = false;
    _hasPermission = false;
    _registeredToken = null;
    unawaited(_tokens?.cancel());
    unawaited(_opened?.cancel());
    unawaited(_received?.cancel());
    _tokens = null;
    _opened = null;
    _received = null;
  }
}
