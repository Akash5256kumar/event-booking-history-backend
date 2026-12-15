import 'package:booking_hub/core/network/booking_api.dart';
import 'package:booking_hub/core/storage/preferences_store.dart';
import 'package:booking_hub/main.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedOutApi extends BookingApi {
  @override
  Future<Json?> restore() async => null;
}

class _BookingsApi extends BookingApi {
  @override
  Future<Json?> restore() async => {
    'id': 1,
    'name': 'Asha Rao',
    'onboarding_completed': true,
  };

  static const booking = {
    'id': 42,
    'title': 'Delhi to Mumbai',
    'subcategory': 'flight',
    'booking_status': 'confirmed',
    'payment_status': 'paid',
    'booking_reference': 'FLOW42',
    'provider': 'Sandbox Airlines',
    'timeline': 'upcoming',
    'start_datetime': '2027-01-10T13:00:00Z',
  };

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async => switch (path) {
    '/bookings/summary' => {
      'data': {'total': 1, 'upcoming': 1, 'active': 0, 'past': 0},
    },
    '/bookings' => {
      'data': [booking],
      'meta': {'last_page': 1},
    },
    '/bookings/42' => {'data': booking},
    '/events/upcoming' || '/connected-accounts' => {'data': []},
    _ => throw StateError('Unexpected request: $path'),
  };
}

class _EmailHistoryApi extends _BookingsApi {
  Object? historyRequest;

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async {
    if (path == '/connected-accounts') {
      return {
        'data': [
          {
            'id': 12,
            'provider': 'gmail',
            'email': 'asha@example.test',
            'status': 'active',
            'sync_enabled': true,
          },
        ],
      };
    }
    if (path == '/connected-accounts/12/sync-history' && method == 'POST') {
      historyRequest = data;
      return {
        'data': {'queued': true},
      };
    }
    return super.request(path, method: method, data: data, query: query);
  }
}

class _OnboardingApi extends _BookingsApi {
  @override
  Future<Json?> restore() async => {
    ...?await super.restore(),
    'onboarding_completed': false,
  };
}

void main() {
  test(
    'sign-out unregisters the saved notification token after restart',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final requests = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://booking.example.test'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            final data = switch (request.path) {
              '/auth/login' => {
                'token': 'test-session',
                'user': {'id': 1},
              },
              '/auth/me' => {'id': 1},
              _ => null,
            };
            handler.resolve(
              Response(requestOptions: request, data: {'data': data}),
            );
          },
        ),
      );

      final firstRun = BookingApi(dio: dio);
      await firstRun.startSession('/auth/login', {});
      await firstRun.registerPushToken('example-notification-token', 'android');

      final restarted = BookingApi(dio: dio);
      await restarted.restore();
      await restarted.endSession();

      final deviceRequests = requests.where(
        (request) => request.path == '/devices',
      );
      expect(deviceRequests.map((request) => request.method), [
        'POST',
        'DELETE',
      ]);
      expect(deviceRequests.last.data, {
        'fcm_token': 'example-notification-token',
      });
      expect(requests.last.path, '/auth/logout');
      expect(await BookingApi(dio: dio).restore(), isNull);
    },
  );

  testWidgets('shows the intro once before sign-in on first launch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesStore(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      BookingHub(api: _SignedOutApi(), preferences: preferences),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('All your bookings\n& events in one place'),
      findsOneWidget,
    );

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to see your bookings'), findsOneWidget);
    expect(preferences.introSeen, isTrue);
  });

  testWidgets('opens sign-in and switches to registration', (tester) async {
    await tester.pumpWidget(BookingHub(api: _SignedOutApi()));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to see your bookings'), findsOneWidget);

    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm password'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('opens an imported booking from the bookings tab', (
    tester,
  ) async {
    await tester.pumpWidget(BookingHub(api: _BookingsApi()));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Asha Rao'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delhi to Mumbai'));
    await tester.pumpAndSettle();
    expect(find.text('Booking details'), findsOneWidget);
    expect(find.text('FLOW42'), findsOneWidget);
    expect(find.text('My Bookings'), findsNothing);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
  });

  testWidgets('queues a history import from the mailbox card', (tester) async {
    final api = _EmailHistoryApi();
    await tester.pumpWidget(BookingHub(api: api));
    await tester.pumpAndSettle();

    final accounts = find.text('Accounts');
    await tester.ensureVisible(accounts);
    await tester.tap(accounts);
    await tester.pumpAndSettle();

    final history = find.text('Sync email history');
    await tester.scrollUntilVisible(history, 200);
    await tester.ensureVisible(history);
    await tester.pumpAndSettle();
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.text('Custom date range'), findsOneWidget);
    expect(find.text('Last 30 days'), findsOneWidget);
    await tester.tap(find.text('Last 7 days'));
    await tester.pumpAndSettle();

    expect(api.historyRequest, {'period': 'last_7_days'});
    expect(find.textContaining('History import queued'), findsOneWidget);
  });

  testWidgets('returns to the email step from onboarding accounts', (
    tester,
  ) async {
    await tester.pumpWidget(BookingHub(api: _OnboardingApi()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gmail and Outlook'));
    await tester.pumpAndSettle();

    expect(find.text('Connect Gmail'), findsOneWidget);
    expect(find.text('Connect Outlook'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Finish setup'), findsOneWidget);
  });
}
