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
import 'features/intro/intro_page.dart';
import 'features/notifications/notifications_page.dart';
import 'features/notifications/reminders_page.dart';
import 'features/profile/profile_page.dart';
import 'l10n/gen/app_localizations.dart';
import 'shared/hub_nav_bar.dart';
import 'shared/history_import_watcher.dart';
import 'shared/hub_widgets.dart';
import 'shared/motion.dart';
import 'shared/remote_bloc.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = PreferencesStore(await SharedPreferences.getInstance());
  await AppInfo.load();
  runApp(
    BookingHub(
      api: BookingApi(),
      theme: ThemeModeController(preferences),
      preferences: preferences,
    ),
  );
}

class BookingHub extends StatefulWidget {
  const BookingHub({
    required this.api,
    this.theme,
    this.preferences,
    super.key,
  });
  final BookingApi api;
  final ThemeModeController? theme;

  /// When null (tests), the first-launch intro is skipped.
  final PreferencesStore? preferences;

  @override
  State<BookingHub> createState() => _BookingHubState();
}

class _BookingHubState extends State<BookingHub> {
  late final _auth = AuthenticationBloc(widget.api)..add(RestoreSession());
  final _refresh = _RouterRefresh();
  late final StreamSubscription<AuthenticationState> _authChanges;
  late final GoRouter _router;
  late final PushRegistration _push;
  late final _imports = HistoryImportWatcher(widget.api);
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  int? _pushUser;
  late bool _introSeen = widget.preferences?.introSeen ?? true;

  void _finishIntro() {
    _introSeen = true;
    unawaited(widget.preferences?.markIntroSeen());
    _router.go('/login');
  }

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
        _imports.stop();
      } else {
        unawaited(_push.start());
        unawaited(
          _imports.check(),
        ); // resumes live updates for an unfinished import
      }
    });
    _router = GoRouter(
      initialLocation: '/home',
      refreshListenable: _refresh,
      redirect: (_, route) {
        final path = route.uri.path;
        final auth = _auth.state;
        if (auth.user == null) {
          if (!_introSeen) return path == '/intro' ? null : '/intro';
          if (auth.loading && path != '/login') {
            return path == '/splash' ? null : '/splash';
          }
          return path == '/login' ? null : '/login';
        }
        if (route.uri.host == 'oauth-complete' || path == '/oauth-complete') {
          final emailSetup =
              auth.user?['onboarding_completed'] == false &&
              route.uri.queryParameters['provider'] != 'google_calendar';
          return Uri(
            path: route.uri.queryParameters['provider'] == 'google_calendar'
                ? '/calendars'
                : emailSetup
                ? '/onboarding/accounts'
                : '/accounts',
            queryParameters: {
              'status': route.uri.queryParameters['status'] ?? 'error',
              if (emailSetup) 'email': '1',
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
        GoRoute(
          path: '/intro',
          builder: (_, _) => IntroPage(onDone: _finishIntro),
        ),
        GoRoute(path: '/login', builder: (_, _) => const AuthenticationPage()),
        GoRoute(
          path: '/onboarding',
          builder: (_, state) => BlocProvider(
            create: (_) => OnboardingBloc(api),
            child: OnboardingPage(
              emailStep: state.uri.queryParameters['email'] == '1',
            ),
          ),
          routes: [GoRoute(path: 'accounts', builder: _connectedAccounts)],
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
              builder: (_, state) {
                final requested = state.uri.queryParameters['timeline'];
                final timeline = BookingsPage.timelines.contains(requested)
                    ? requested!
                    : BookingsPage.defaultTimeline;
                // Keyed so opening another tab from Home starts a fresh list.
                return BlocProvider(
                  key: ValueKey(timeline),
                  create: (_) => BookingBloc(api)
                    ..add(LoadRemote(query: BookingsPage.queryFor(timeline))),
                  child: BookingsPage(initialTimeline: timeline),
                );
              },
            ),
            GoRoute(path: '/events', builder: (_, _) => const EventsPage()),
            GoRoute(path: '/calendar', builder: (_, _) => const CalendarPage()),
            GoRoute(
              path: '/profile',
              builder: (_, _) => BlocProvider(
                create: (_) => ProfileBloc(api),
                child: const ProfilePage(),
              ),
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
                  create: (_) =>
                      EventDetailsBloc(api, id)..add(const LoadRemote()),
                  child: const EventDetailsPage(),
                );
              },
            ),
          ],
        ),
        GoRoute(path: '/accounts', builder: _connectedAccounts),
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

  Widget _connectedAccounts(BuildContext context, GoRouterState state) =>
      MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) =>
                ConnectedAccountsBloc(widget.api)..add(const LoadRemote()),
          ),
          BlocProvider(create: (_) => AccountSyncBloc(widget.api)),
        ],
        child: ConnectedAccountsPage(
          callback: state.uri.queryParameters['status'],
        ),
      );

  @override
  void dispose() {
    unawaited(_authChanges.cancel());
    _push.stop();
    _imports.dispose();
    _router.dispose();
    _refresh.dispose();
    unawaited(_auth.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiRepositoryProvider(
    providers: [
      RepositoryProvider.value(value: widget.api),
      RepositoryProvider.value(value: _imports),
    ],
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

  static const paths = [
    '/home',
    '/bookings',
    '/events',
    '/calendar',
    '/profile',
  ];
  static const titles = [
    'SolutionBowl',
    'My bookings',
    'Discover\nevents',
    'Your\ncalendar',
    'Your profile',
  ];
  static const subtitles = [
    '',
    'Every trip, ticket and reservation in one place.',
    'Find concerts, sports and meetups near you.',
    'Bookings and events, day by day.',
    'Manage your account, alerts and data.',
  ];
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rootPath = '/${path.split('/')[1]}';
    final selected = paths.indexOf(rootPath);
    final isDetail = path != rootPath;
    return Scaffold(
      appBar: isDetail
          ? null
          : AppBar(
              // Every tab other than Home offers a way back to Home.
              leading: selected != 0
                  ? BackButton(onPressed: () => context.go('/home'))
                  : null,
              title: selected == 0 ? const BrandMark(size: 42) : null,
              centerTitle: false,
              titleSpacing: selected == 0 ? 20 : null,
              actions: [
                if (selected == 3)
                  IconButton(
                    onPressed: () => context.push('/calendars'),
                    icon: const HubSvgIcon('accounts/link'),
                    tooltip: 'Connected calendars',
                  ),
                IconButton(
                  onPressed: () => context.push('/notifications'),
                  icon: const HubSvgIcon('actions/notification'),
                  tooltip: 'Notifications',
                ),
                if (selected == 0)
                  IconButton(
                    onPressed: () => context.go('/profile'),
                    icon: const HubSvgIcon('navigation/profile'),
                    tooltip: 'Profile',
                  ),
              ],
            ),
      body: isDetail
          ? child
          : SafeArea(
              // Home and Events draw their own scrolling headers.
              child: selected <= 0 || selected == 2
                  ? child
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          child: Reveal(
                            key: ValueKey(selected),
                            child: HubHeader(
                              titles[selected],
                              subtitles[selected],
                            ),
                          ),
                        ),
                        Expanded(child: child),
                      ],
                    ),
            ),
      bottomNavigationBar: HubNavBar(
        selectedIndex: selected,
        onSelected: (index) => context.go(paths[index]),
        items: const [
          (icon: 'navigation/home', label: 'Home'),
          (icon: 'navigation/bookings', label: 'Bookings'),
          (icon: 'navigation/events', label: 'Events'),
          (icon: 'navigation/calendar', label: 'Calendar'),
          (icon: 'navigation/profile', label: 'Profile'),
        ],
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: const Image(
                      image: AssetImage('assets/images/travel_onboarding.jpg'),
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Track bookings.\nDiscover events.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Stay organised, all in one place.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 28),
                  const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ],
              ),
            ),
          ),
        ),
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
