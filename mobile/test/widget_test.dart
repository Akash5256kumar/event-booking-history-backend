import 'package:booking_hub/core/network/booking_api.dart';
import 'package:booking_hub/core/storage/preferences_store.dart';
import 'package:booking_hub/core/theme/app_theme.dart';
import 'package:booking_hub/features/bookings/booking_details_page.dart';
import 'package:booking_hub/features/calendar/calendar_page.dart';
import 'package:booking_hub/features/calendar/calendars_page.dart';
import 'package:booking_hub/features/connected_accounts/connected_accounts_page.dart';
import 'package:booking_hub/features/connected_accounts/mailbox_sync_card.dart';
import 'package:booking_hub/features/event_discovery/city_search_field.dart';
import 'package:booking_hub/features/event_discovery/nearby_location.dart';
import 'package:booking_hub/main.dart';
import 'package:booking_hub/shared/history_import_watcher.dart';
import 'package:booking_hub/shared/hub_widgets.dart';
import 'package:booking_hub/shared/remote_bloc.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
    'email': 'asha@example.test',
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
    'travel_class': 'Economy',
    'passenger_details': [
      {'name': 'Asha Rao', 'seat': '12A', 'status': 'Confirmed'},
    ],
    'details': [
      {'label': 'Flight number', 'value': 'SB 204'},
      {'label': 'Gate', 'value': 'B7'},
    ],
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
    '/calendars' => {
      'data': [
        {
          'id': 1,
          'name': 'Primary calendar',
          'email': 'long.calendar.address@example.test',
          'status': 'active',
        },
        {'id': 2, 'name': 'Work calendar', 'status': 'active'},
      ],
    },
    '/preferences' => {'data': <String, dynamic>{}},
    '/events/states' => {'data': []},
    '/events/upcoming' ||
    '/events/trending' ||
    '/calendar' ||
    '/connected-accounts' => {'data': []},
    _ => throw StateError('Unexpected request: $path'),
  };
}

class _TravelUpdateApi extends _BookingsApi {
  static final Json updated = {
    ..._BookingsApi.booking,
    'details': [
      {'label': 'Flight number', 'value': 'SB 204'},
      {'label': 'Gate', 'value': 'B12'},
    ],
    'live_status_url':
        'https://www.google.com/search?q=SB204%20flight%20status',
    'last_change': {
      'at': '2027-01-10T09:00:00Z',
      'summary': 'Your departure gate has changed.',
      'fields': ['details'],
      'changes': {
        'details': {
          'old': {'Gate': 'B7'},
          'new': {'Gate': 'B12'},
        },
      },
    },
  };

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async => switch (path) {
    '/bookings' => {
      'data': [updated],
      'meta': {'last_page': 1},
    },
    '/bookings/42' => {'data': updated},
    _ => await super.request(path, method: method, data: data, query: query),
  };
}

class _CalendarAndCitiesApi extends _BookingsApi {
  final cityQueries = <Json?>[];

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async {
    if (path == '/events/cities') {
      cityQueries.add(query);
      return {
        'data': [
          {'city': 'Delhi', 'country': 'IN', 'events_count': 42},
          {'city': 'Dehradun', 'country': 'IN', 'events_count': 5},
        ],
      };
    }
    if (path == '/calendar') {
      final month = DateTime.parse('${query!['from']}');
      String at(int day, int hour) => DateTime(
        month.year,
        month.month,
        day,
        hour,
      ).toUtc().toIso8601String();
      return {
        'data': [
          {
            'kind': 'booking',
            'id': 42,
            'title': 'Taj Hotel Goa',
            'start': at(9, 14),
            'end': at(11, 11),
          },
          {
            'kind': 'event',
            'id': 7,
            'title': 'Coldplay Live',
            'start': at(9, 19),
            'end': null,
          },
        ],
      };
    }
    return super.request(path, method: method, data: data, query: query);
  }
}

class _ManualBookingApi extends _BookingsApi {
  Json? saved;

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async {
    if ((path == '/bookings' && method == 'POST') ||
        (path == '/bookings/42' && method == 'PATCH')) {
      saved = {'method': method, 'data': data};
      return {'data': _BookingsApi.booking};
    }
    return super.request(path, method: method, data: data, query: query);
  }
}

class _EmailHistoryApi extends _BookingsApi {
  Object? historyRequest;
  int accountLoads = 0;

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async {
    if (path == '/connected-accounts') {
      accountLoads++;
      return {
        'data': [
          {
            'id': 12,
            'provider': 'gmail',
            'email': 'asha@example.test',
            'status': 'active',
            'sync_enabled': true,
            'latest_history_sync': {
              'status': 'success',
              'completed_at': null,
              'messages_seen': 40,
              'messages_checked': 18,
              'bookings_created': 3,
            },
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

class _QueryRecordingApi extends _BookingsApi {
  final bookingQueries = <Json>[];

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) {
    if (path == '/bookings') bookingQueries.add({...?query});
    return super.request(path, method: method, data: data, query: query);
  }
}

class _NoBookingsApi extends _BookingsApi {
  _NoBookingsApi({required this.mailboxes});

  final List<Json> mailboxes;

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async => switch (path) {
    '/bookings' => {
      'data': const [],
      'meta': {'last_page': 1},
    },
    '/connected-accounts' => {'data': mailboxes},
    _ => super.request(path, method: method, data: data, query: query),
  };
}

class _FilterApi extends _QueryRecordingApi {
  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async => path == '/bookings/providers'
      ? {
          'data': ['IndiGo', 'Sandbox Airlines'],
        }
      : super.request(path, method: method, data: data, query: query);
}

class _SavedCityApi extends _BookingsApi {
  final eventQueries = <String, List<Json>>{};

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) {
    if (path.startsWith('/events/')) {
      eventQueries.putIfAbsent(path, () => []).add({...?query});
    }
    if (path == '/preferences') {
      return Future.value({
        'data': {'event_city': 'Gurugram'},
      });
    }
    if (path == '/events/cities') return Future.value({'data': []});
    return super.request(path, method: method, data: data, query: query);
  }
}

class _NearbyApi extends _BookingsApi {
  final eventQueries = <(String, Json)>[];

  static const nearEvent = {
    'id': 7,
    'title': 'Cyber Hub gig',
    'venue': 'Cyber Hub',
    'city': 'Gurugram',
    'distance_km': 3.24,
    'start_datetime': '2027-01-05T14:30:00Z',
    'event_status': 'scheduled',
  };

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) {
    if (path.startsWith('/events/') && path != '/events/states') {
      eventQueries.add((path, {...?query}));
    }
    return switch (path) {
      '/events/states' => Future.value({
        'data': [
          {'state': 'Haryana', 'country': 'IN', 'events_count': 3},
        ],
      }),
      '/events/nearby' => Future.value({
        'data': [nearEvent],
        'meta': {'last_page': 1},
      }),
      '/events/trending' => Future.value({
        'data': const [],
        'meta': {'last_page': 1},
      }),
      _ => super.request(path, method: method, data: data, query: query),
    };
  }
}

class _FakeLocator implements NearbyLocator {
  _FakeLocator(this.answer);
  NearbyLocation answer;
  int asked = 0;
  int settingsOpened = 0;

  @override
  Future<NearbyLocation> current() async {
    asked++;
    return answer;
  }

  @override
  Future<void> openAppSettings() async => settingsOpened++;

  @override
  Future<void> openLocationSettings() async => settingsOpened++;
}

class _OnboardingApi extends _BookingsApi {
  @override
  Future<Json?> restore() async => {
    ...?await super.restore(),
    'onboarding_completed': false,
  };
}

void main() {
  test('a failed mailbox connection says why', () {
    expect(
      ConnectedAccountsPage.connectError('conflict'),
      contains('already connected to another Tracely account'),
    );
    expect(
      ConnectedAccountsPage.connectError('scope_missing'),
      contains('tick the box'),
    );
    expect(
      ConnectedAccountsPage.connectError(null),
      'The email account could not be connected. Try again.',
    );
  });

  test('a new mailbox counts as syncing only until its first sync', () {
    final now = DateTime.utc(2026, 12, 30, 10);
    Json mailbox(Map<String, Object?> extra) => {
      'status': 'active',
      'connected_at': '2026-12-30T09:58:00Z',
      'last_synced_at': null,
      ...extra,
    };
    bool waiting(Json account) =>
        HistoryImportWatcher.awaitingFirstSync(account, now: now);

    expect(waiting(mailbox({})), isTrue);
    expect(
      waiting(mailbox({'last_synced_at': '2026-12-30T09:59:00Z'})),
      isFalse,
    );
    expect(waiting(mailbox({'status': 'paused'})), isFalse);
    expect(waiting(mailbox({'connected_at': '2026-12-30T09:00:00Z'})), isFalse);
  });

  testWidgets('a just-connected mailbox shows that its inbox is syncing', (
    tester,
  ) async {
    final account = {
      'id': 7,
      'provider': 'gmail',
      'email': 'asha@example.test',
      'status': 'active',
      'connected_at': DateTime.now().toUtc().toIso8601String(),
      'last_synced_at': null,
    };
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: MailboxSyncCard(account)),
      ),
    );
    expect(find.text('Syncing your inbox…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Not synced yet'), findsNothing);
  });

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
    expect(find.byType(BrandMark), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to see your bookings'), findsOneWidget);
    expect(find.byType(BrandMark), findsOneWidget);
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
    await tester.scrollUntilVisible(find.text('Gate'), 200);
    expect(find.text('Asha Rao'), findsOneWidget);
    expect(find.text('12A'), findsOneWidget);
    expect(find.text('SB 204'), findsOneWidget);
    expect(find.text('B7'), findsOneWidget);
    expect(find.text('My Bookings'), findsNothing);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
  });

  testWidgets('shows an emailed gate change and the live status link', (
    tester,
  ) async {
    await tester.pumpWidget(BookingHub(api: _TravelUpdateApi()));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Bookings'));
    await tester.pumpAndSettle();
    expect(find.text('Gate updated'), findsOneWidget);

    await tester.tap(find.text('Delhi to Mumbai'));
    await tester.pumpAndSettle();
    expect(find.text('Gate updated'), findsOneWidget);
    expect(find.text('Your departure gate has changed.'), findsOneWidget);
    expect(find.text('B7'), findsOneWidget);
    expect(find.text('Live status'), findsOneWidget);
  });

  testWidgets('the month marks booked days with titled chips', (tester) async {
    await tester.pumpWidget(
      RepositoryProvider<BookingApi>.value(
        value: _CalendarAndCitiesApi(),
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CalendarPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // A three-day hotel stay shows a chip on each of its days.
    expect(find.text('Taj Hotel Goa'), findsAtLeastNWidgets(3));
    expect(find.text('Coldplay Live'), findsAtLeastNWidgets(1));
    expect(find.text('Bookings'), findsOneWidget);

    // Day 10 has only the hotel: the agenda drops the concert, its chip stays.
    await tester.tap(find.bySemanticsLabel(RegExp(r' 10, 1 scheduled')));
    await tester.pumpAndSettle();
    expect(find.text('Coldplay Live'), findsOneWidget);
  });

  testWidgets('one letter suggests cities and picking one loads it', (
    tester,
  ) async {
    final api = _CalendarAndCitiesApi();
    final city = TextEditingController();
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: CitySearchField(
              api: api,
              controller: city,
              country: 'IN',
              onSelected: () => loads++,
            ),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'd');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(api.cityQueries.single, {'q': 'd', 'country': 'IN'});
    expect(find.text('42 events'), findsOneWidget);

    await tester.tap(find.text('Dehradun'));
    await tester.pumpAndSettle();
    expect(city.text, 'Dehradun');
    expect(loads, 1);
  });

  testWidgets('adds a booking by hand and edits it from its details', (
    tester,
  ) async {
    final api = _ManualBookingApi();
    await tester.pumpWidget(BookingHub(api: api));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('New booking'), findsOneWidget);

    await tester.tap(find.text('Event'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Title'),
      'Coldplay night',
    );
    await tester.tap(find.text('Save booking'));
    await tester.pumpAndSettle();

    expect(api.saved, {
      'method': 'POST',
      'data': {
        'category': 'entertainment',
        'title': 'Coldplay night',
        'payment_status': 'unknown',
      },
    });
    expect(find.text('Booking details'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit booking'));
    await tester.pumpAndSettle();
    expect(find.text('Edit booking'), findsOneWidget);
    expect(find.text('FLOW42'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Booking reference / PNR'),
      '',
    );
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(api.saved?['method'], 'PATCH');
    final changes = api.saved?['data'] as Json;
    expect(changes.containsKey('booking_reference'), isTrue);
    expect(changes['booking_reference'], isNull);
    expect(changes['title'], 'Delhi to Mumbai');
    expect(find.text('Booking details'), findsOneWidget);
  });

  testWidgets('home metrics open bookings on the matching tab', (tester) async {
    final api = _QueryRecordingApi();
    await tester.pumpWidget(BookingHub(api: api));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Active now'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Active'))
          .selected,
      isTrue,
    );
    expect(api.bookingQueries.last, {'timeline': 'live'});

    // Pull to refresh reloads the same tab without leaving the list.
    final before = api.bookingQueries.length;
    await tester.fling(find.byType(ListView).last, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(api.bookingQueries.length, before + 1);
    expect(api.bookingQueries.last, {'timeline': 'live'});

    await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Total bookings'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'All'))
          .selected,
      isTrue,
    );
    expect(api.bookingQueries.last.containsKey('timeline'), isFalse);
  });

  testWidgets('main tabs fit a narrow phone with larger text', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(BookingHub(api: _BookingsApi()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(BrandMark), findsOneWidget);

    for (final tab in ['Bookings', 'Events', 'Calendar', 'Profile']) {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$tab overflowed');
      expect(
        find.byType(BrandMark),
        findsNothing,
        reason: '$tab shows the logo',
      );
    }
  });

  testWidgets('connected calendars separates the notice, button and cards', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider(
          create: (_) => CalendarsBloc(_BookingsApi())..add(const LoadRemote()),
          child: const CalendarsPage(callback: 'success'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final notice = tester.getRect(find.byType(HubNotice));
    final connect = tester.getRect(
      find.byWidgetPredicate((w) => w is FilledButton),
    );
    final cards = find.byType(Card);
    final primary = tester.getRect(cards.first);
    final work = tester.getRect(cards.last);

    expect(connect.top - notice.bottom, greaterThanOrEqualTo(12));
    expect(primary.top - connect.bottom, greaterThanOrEqualTo(16));
    expect(work.top - primary.bottom, greaterThanOrEqualTo(12));
    expect(find.text('long.calendar.address@example.test'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('connected calendars can return after OAuth and from Calendar', (
    tester,
  ) async {
    await tester.pumpWidget(BookingHub(api: _BookingsApi()));
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(NavigationBar)));

    router.go('/oauth-complete?provider=google_calendar&status=success');
    await tester.pumpAndSettle();
    expect(find.text('Google Calendar connected.'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Your\ncalendar'), findsOneWidget);

    await tester.tap(find.byTooltip('Connected calendars'));
    await tester.pumpAndSettle();
    expect(find.text('Connected calendars'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Your\ncalendar'), findsOneWidget);
  });

  testWidgets('queues a history import from the mailbox card', (tester) async {
    final api = _EmailHistoryApi();
    await tester.pumpWidget(BookingHub(api: api));
    await tester.pumpAndSettle();

    final accounts = find.text('Accounts');
    await tester.scrollUntilVisible(
      accounts,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(accounts);
    await tester.pumpAndSettle();
    expect(find.byType(BrandMark), findsNothing);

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
    expect(find.text('We are processing your emails'), findsOneWidget);
    expect(find.textContaining('notification and an email'), findsOneWidget);
    await tester.ensureVisible(find.text('Got it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('We are processing your emails'), findsNothing);
    expect(find.text('Processing your email history…'), findsOneWidget);
    expect(
      find.text('18 of 40 emails checked · 3 bookings found'),
      findsOneWidget,
    );

    // While the import runs the app checks again on its own.
    final loads = api.accountLoads;
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(api.accountLoads, greaterThan(loads));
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
    await tester.tap(find.text('Gmail, Outlook & Zoho'));
    await tester.pumpAndSettle();

    expect(find.text('Connect Gmail'), findsOneWidget);
    expect(find.text('Connect Outlook'), findsOneWidget);
    expect(find.text('Connect Zoho Mail'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Finish setup'), findsOneWidget);
  });

  testWidgets('an empty list asks to connect email only without a mailbox', (
    tester,
  ) async {
    Future<void> openAllBookings(BookingApi api) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(BookingHub(api: api));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Bookings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
    }

    await openAllBookings(_NoBookingsApi(mailboxes: const []));
    expect(find.text('Connect email'), findsOneWidget);

    await openAllBookings(
      _NoBookingsApi(
        mailboxes: [
          {
            'id': 1,
            'provider': 'gmail',
            'email': 'asha@example.test',
            'status': 'active',
            'connected_at': '2026-12-01T10:00:00Z',
            'last_synced_at': '2026-12-31T07:48:00Z',
          },
        ],
      ),
    );
    expect(find.text('Connect email'), findsNothing);
    expect(
      find.text(
        'Bookings from your connected email will show up here as they arrive.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('booking filters use chips and show how many are on', (
    tester,
  ) async {
    final api = _FilterApi();
    await tester.pumpWidget(BookingHub(api: api));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Bookings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More booking filters'));
    await tester.pumpAndSettle();
    expect(find.text('Filter bookings'), findsOneWidget);
    // The timeline tabs already cover status, and "Any" is not an order.
    expect(find.text('Status'), findsNothing);
    expect(find.text('Any'), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Soonest first'))
          .selected,
      isTrue,
    );
    expect(find.text('Any provider'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Travel'));
    await tester.ensureVisible(
      find.widgetWithText(ChoiceChip, 'Recently added'),
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Recently added'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show results'));
    await tester.pumpAndSettle();

    expect(api.bookingQueries.last, {
      'timeline': 'upcoming',
      'category': 'travel',
      'sort': 'created_desc',
    });
    expect(
      find.descendant(of: find.byType(Badge), matching: find.text('1')),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('More booking filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(api.bookingQueries.last, {'timeline': 'upcoming'});
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
  });

  testWidgets('home and events start from the saved event city', (
    tester,
  ) async {
    final api = _SavedCityApi();
    await tester.pumpWidget(BookingHub(api: api));
    await tester.pumpAndSettle();
    // Gurugram has no events in this fake, so Home falls back to India.
    expect(api.eventQueries['/events/upcoming']!.map((q) => q['city']), [
      'Gurugram',
      null,
    ]);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Events'));
    await tester.pumpAndSettle();
    expect(api.eventQueries['/events/trending']!.last['city'], 'Gurugram');
    expect(find.widgetWithText(TextField, 'Gurugram'), findsOneWidget);
  });

  testWidgets('a link in booking details shows its site and opens', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LinkedText(
            'Pass: https://www.tickets.example/pass/8842?token=abc. Show at gate',
          ),
        ),
      ),
    );

    expect(find.text('tickets.example'), findsOneWidget);
    expect(find.textContaining('token=abc'), findsNothing);
    expect(find.byIcon(Icons.open_in_new_rounded), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('tickets.example'),
        matching: find.byType(InkWell),
      ),
      findsOneWidget,
    );
    expect(
      LinkedText.shownText('See https://a.example/x/y, then go'),
      'See a.example, then go',
    );
  });

  group('nearby events', () {
    late NearbyLocator original;
    setUp(() => original = nearbyLocator);
    tearDown(() => nearbyLocator = original);

    Future<_NearbyApi> openEvents(WidgetTester tester) async {
      // A tall phone, so the list below the filters is on screen.
      tester.view.physicalSize = const Size(1080, 3200);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final api = _NearbyApi();
      await tester.pumpWidget(BookingHub(api: api));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Events'));
      await tester.pumpAndSettle();
      return api;
    }

    testWidgets('Nearby asks for location and lists events around it', (
      tester,
    ) async {
      final locator = _FakeLocator(Located(28.4951, 77.0889));
      nearbyLocator = locator;
      final api = await openEvents(tester);
      expect(locator.asked, 0);

      await tester.tap(find.text('Nearby'));
      await tester.pumpAndSettle();
      expect(locator.asked, 1);
      // Sent rounded to about 1 km, never the exact position.
      expect(api.eventQueries.last.$1, '/events/nearby');
      expect(api.eventQueries.last.$2, {
        'lat': 28.5,
        'lng': 77.09,
        'radius_km': 25,
      });
      expect(find.text('Events within 25 km of you'), findsOneWidget);
      expect(find.textContaining('3.2 km away'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, '10 km'));
      await tester.pumpAndSettle();
      expect(api.eventQueries.last.$2['radius_km'], 10);
      expect(locator.asked, 1);
    });

    testWidgets('a refused location explains how to fix it', (tester) async {
      final locator = _FakeLocator(const LocationDenied(forever: true));
      nearbyLocator = locator;
      final api = await openEvents(tester);

      await tester.tap(find.text('Nearby'));
      await tester.pumpAndSettle();
      expect(find.text('Location is off for Tracely'), findsOneWidget);
      expect(api.eventQueries.where((q) => q.$1 == '/events/nearby'), isEmpty);
      await tester.ensureVisible(find.text('Open settings'));
      await tester.tap(find.text('Open settings'));
      expect(locator.settingsOpened, 1);

      await tester.ensureVisible(find.text('Choose a city instead'));
      await tester.tap(find.text('Choose a city instead'));
      await tester.pumpAndSettle();
      expect(api.eventQueries.last.$1, '/events/trending');
    });

    testWidgets('picking a state narrows the events', (tester) async {
      final api = await openEvents(tester);

      await tester.tap(find.text('All states'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Haryana').last);
      await tester.pumpAndSettle();
      expect(api.eventQueries.last.$1, '/events/trending');
      expect(api.eventQueries.last.$2, {'country': 'IN', 'state': 'Haryana'});
    });
  });
}
