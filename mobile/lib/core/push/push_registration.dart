import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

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
      if (generation != _generation) return;
      final messaging = FirebaseMessaging.instance;
      final permission = await messaging.requestPermission();
      if (permission.authorizationStatus == AuthorizationStatus.denied ||
          generation != _generation) {
        return;
      }
      _opened = FirebaseMessaging.onMessageOpenedApp.listen(_open);
      _received = FirebaseMessaging.onMessage.listen((message) {
        final title = message.notification?.title;
        if (title != null) foregroundMessage(title);
      });
      final initial = await messaging.getInitialMessage();
      if (initial != null && generation == _generation) _open(initial);
      _tokens = messaging.onTokenRefresh.listen(
        (token) => unawaited(_register(token, generation)),
      );
      final token = await messaging.getToken();
      if (token != null) await _register(token, generation);
    } catch (error) {
      if (generation == _generation) {
        foregroundMessage('Push registration is unavailable on this device.');
      }
      _initialization = null;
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
    if (generation != _generation) return;
    try {
      await api.registerPushToken(
        token,
        defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      );
    } on ApiFailure catch (_) {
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
    unawaited(_tokens?.cancel());
    unawaited(_opened?.cancel());
    unawaited(_received?.cancel());
    _tokens = null;
    _opened = null;
    _received = null;
  }
}
