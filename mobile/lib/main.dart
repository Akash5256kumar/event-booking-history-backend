import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/constants/app_config.dart';
import 'core/constants/app_info.dart';
import 'core/network/booking_api.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_controller.dart';
import 'core/storage/preferences_store.dart';
import 'core/push/push_registration.dart';
import 'features/authentication/authentication_bloc.dart';
import 'features/authentication/authentication_page.dart';
import 'features/bookings/booking_bloc.dart';
import 'features/bookings/booking_details_page.dart';
import 'features/bookings/bookings_page.dart';
import 'features/calendar/calendar_page.dart';
import 'features/calendar/calendars_page.dart';
import 'features/connected_accounts/connected_accounts_bloc.dart';
import 'features/connected_accounts/connected_accounts_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/documents/documents_page.dart';
import 'features/event_discovery/events_page.dart';
import 'features/notifications/notifications_page.dart';
import 'features/notifications/reminders_page.dart';
import 'features/profile/profile_page.dart';
import 'l10n/gen/app_localizations.dart';
import 'shared/hub_widgets.dart';
import 'shared/remote_bloc.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = PreferencesStore(await SharedPreferences.getInstance());
  await AppInfo.load();
  runApp(
    BookingHub(api: BookingApi(), theme: ThemeModeController(preferences)),
  );
}

class BookingHub extends StatefulWidget {
  const BookingHub({required this.api, this.theme, super.key});
  final BookingApi api;
  final ThemeModeController? theme;

  @override
  State<BookingHub> createState() => _BookingHubState();
}

class _BookingHubState extends State<BookingHub> {
  late final _auth = AuthenticationBloc(widget.api)..add(RestoreSession());
  final _refresh = _RouterRefresh();
  late final StreamSubscription<AuthenticationState> _authChanges;
  late final GoRouter _router;
  late final PushRegistration _push;
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  int? _pushUser;

  @override
  void initState() {
    super.initState();
    final api = widget.api;
    _push = PushRegistration(
      api,
      (route) {
        final path = notificationPath(route);
        if (path != null && _auth.state.user != null && mounted) {
          unawaited(_router.push<void>(path));
        }
      },
      (message) => _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(message)),
      ),
    );
    _authChanges = _auth.stream.listen((state) {
      _refresh.update();
      final user = state.user?['id'] as int?;
      if (user == _pushUser) return;
      _pushUser = user;
      if (user == null) {
        _push.stop();
      } else {
        unawaited(_push.start());
      }
    });
    _router = GoRouter(
      initialLocation: '/home',
      refreshListenable: _refresh,
      redirect: (_, route) {
        final path = route.uri.path;
        final auth = _auth.state;
        if (auth.user == null) {
          if (auth.loading && path != '/login') {
            return path == '/splash' ? null : '/splash';
          }
          return path == '/login' ? null : '/login';
        }
        if (route.uri.host == 'oauth-complete' || path == '/oauth-complete') {
          return Uri(
            path: route.uri.queryParameters['provider'] == 'google_calendar'
                ? '/calendars'
                : '/accounts',
            queryParameters: {
              'status': route.uri.queryParameters['status'] ?? 'error',
            },
          ).toString();
        }
        if (auth.user?['onboarding_completed'] == false &&
            ['/home', '/login', '/splash'].contains(path)) {
          return '/onboarding';
        }
        if (['/login', '/splash'].contains(path)) return '/home';
        return null;
      },
      routes: [
        GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
        GoRoute(path: '/login', builder: (_, _) => const AuthenticationPage()),
        GoRoute(
          path: '/onboarding',
          builder: (_, _) => BlocProvider(
            create: (_) => OnboardingBloc(api),
            child: const OnboardingPage(),
          ),
        ),
        GoRoute(path: '/oauth-complete', builder: (_, _) => const _Splash()),
        ShellRoute(
          builder: (_, state, child) =>
              _Navigation(path: state.uri.path, child: child),
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, _) => BlocProvider(
                create: (_) => DashboardBloc(api)..add(const LoadRemote()),
                child: const DashboardPage(),
              ),
            ),
            GoRoute(
              path: '/bookings',
              builder: (_, _) => BlocProvider(
                create: (_) =>
                    BookingBloc(api)
                      ..add(const LoadRemote(query: {'timeline': 'upcoming'})),
                child: const BookingsPage(),
              ),
            ),
            GoRoute(path: '/events', builder: (_, _) => const EventsPage()),
            GoRoute(path: '/calendar', builder: (_, _) => const CalendarPage()),
          ],
        ),
        GoRoute(
          path: '/bookings/:id',
          builder: (_, state) {
            final id = int.tryParse(state.pathParameters['id']!);
            if (id == null) return const _Missing();
            return BlocProvider(
              create: (_) =>
                  BookingDetailsBloc(api, id)..add(const LoadRemote()),
              child: const BookingDetailsPage(),
            );
          },
        ),
        GoRoute(
          path: '/events/:id',
          builder: (_, state) {
            final id = int.tryParse(state.pathParameters['id']!);
            if (id == null) return const _Missing();
            return BlocProvider(
              create: (_) => EventDetailsBloc(api, id)..add(const LoadRemote()),
              child: const EventDetailsPage(),
            );
          },
        ),
        GoRoute(
          path: '/accounts',
          builder: (_, state) => MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    ConnectedAccountsBloc(api)..add(const LoadRemote()),
              ),
              BlocProvider(create: (_) => AccountSyncBloc(api)),
            ],
            child: ConnectedAccountsPage(
              callback: state.uri.queryParameters['status'],
            ),
          ),
        ),
        GoRoute(
          path: '/calendars',
          builder: (_, state) => BlocProvider(
            create: (_) => CalendarsBloc(api)..add(const LoadRemote()),
            child: CalendarsPage(callback: state.uri.queryParameters['status']),
          ),
        ),
        GoRoute(
          path: '/documents',
          builder: (_, state) => BlocProvider(
            create: (_) => DocumentBloc(
              api,
              bookingId: int.tryParse(
                state.uri.queryParameters['booking_id'] ?? '',
              ),
            )..add(const LoadRemote()),
            child: const DocumentsPage(),
          ),
        ),
        GoRoute(
          path: '/notifications',
          builder: (_, _) => BlocProvider(
            create: (_) => NotificationBloc(api)..add(const LoadRemote()),
            child: const NotificationsPage(),
          ),
        ),
        GoRoute(
          path: '/reminders',
          builder: (_, _) => BlocProvider(
            create: (_) => ReminderBloc(api)..add(const LoadRemote()),
            child: const RemindersPage(),
          ),
        ),
        GoRoute(
          path: '/profile',
          builder: (_, _) => BlocProvider(
            create: (_) => ProfileBloc(api),
            child: const ProfilePage(),
          ),
        ),
        GoRoute(
          path: '/settings',
          builder: (_, _) => BlocProvider(
            create: (_) => SettingsBloc(api)..add(const LoadRemote()),
            child: PreferencesPage(theme: widget.theme),
          ),
        ),
      ],
      errorBuilder: (_, _) => const _Missing(),
    );
  }

  @override
  void dispose() {
    unawaited(_authChanges.cancel());
    _push.stop();
    _router.dispose();
    _refresh.dispose();
    unawaited(_auth.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepositoryProvider.value(
    value: widget.api,
    child: BlocProvider.value(
      value: _auth,
      child: BlocProvider(
        create: (_) => ReminderBloc(widget.api),
        child: ListenableBuilder(
          listenable: widget.theme ?? _refresh,
          builder: (_, _) => MaterialApp.router(
            debugShowCheckedModeBanner: false,
            scaffoldMessengerKey: _messenger,
            title: AppConfig.appName,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: widget.theme?.value ?? ThemeMode.system,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: _router,
          ),
        ),
      ),
    ),
  );
}

class _Navigation extends StatelessWidget {
  const _Navigation({required this.path, required this.child});

  static const paths = ['/home', '/bookings', '/events', '/calendar'];
  static const titles = [
    'Booking Hub',
    'My bookings',
    'Discover events',
    'Calendar',
  ];
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final selected = paths.indexOf(path);
    return Scaffold(
      appBar: AppBar(
        title: selected == 0
            ? Row(
                children: [
                  const BrandMark(size: 34),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppConfig.appName,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              )
            : Text(titles[selected]),
        actions: [
          if (selected == 3)
            IconButton(
              onPressed: () => context.push('/calendars'),
              icon: const Icon(Icons.link),
              tooltip: 'Connected calendars',
            ),
          IconButton(
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_none),
            tooltip: 'Notifications',
          ),
          IconButton(
            onPressed: () => context.push('/profile'),
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Profile',
          ),
        ],
      ),
      body: SafeArea(child: child),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selected,
          onDestinationSelected: (index) => context.go(paths[index]),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.confirmation_number_outlined),
              selectedIcon: Icon(Icons.confirmation_number_rounded),
              label: 'Bookings',
            ),
            NavigationDestination(
              icon: Icon(Icons.explore_outlined),
              selectedIcon: Icon(Icons.explore_rounded),
              label: 'Discover',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_today_outlined),
              selectedIcon: Icon(Icons.calendar_today_rounded),
              label: 'Calendar',
            ),
          ],
        ),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: 68),
          SizedBox(height: 20),
          CircularProgressIndicator(),
        ],
      ),
    ),
  );
}

class _Missing extends StatelessWidget {
  const _Missing();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Page unavailable')),
    body: Center(
      child: TextButton(
        onPressed: () => context.go('/home'),
        child: const Text('Go home'),
      ),
    ),
  );
}

class _RouterRefresh extends ChangeNotifier {
  void update() => notifyListeners();
}
