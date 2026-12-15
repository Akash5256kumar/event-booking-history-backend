import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import '../authentication/authentication_bloc.dart';

class DashboardBloc extends RemoteBloc {
  DashboardBloc(BookingApi api) : super(api, '/bookings/summary');

  @override
  Future<Json> fetch(Json query) async {
    final result = await Future.wait([
      api.object(endpoint),
      api.list('/events/upcoming', query: {'country': 'IN', 'per_page': 3}),
      api.list('/connected-accounts'),
    ]);
    return {
      'data': {
        ...(result[0] as Json),
        'public_events': result[1],
        'accounts': result[2],
      },
    };
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<DashboardBloc>();
    final user = context.watch<AuthenticationBloc>().state.user;
    final text = Theme.of(context).textTheme;
    return RemoteView(
      state: bloc.state,
      retry: () => bloc.add(const LoadRemote()),
      child: () {
        final summary = bloc.state.record!;
        final next = summary['next_booking'] as Json?;
        final accounts = (summary['accounts'] as List).cast<Json>();
        final events = (summary['public_events'] as List).cast<Json>();
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _Overview(name: (user?['name'] as String?) ?? 'there', next: next),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth > 650 ? 4 : 2;
                final width =
                    (constraints.maxWidth - (columns - 1) * 10) / columns;
                final scheme = Theme.of(context).colorScheme;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final item in [
                      (
                        'total',
                        'Total bookings',
                        'bookings/ticket',
                        scheme.primary,
                      ),
                      (
                        'upcoming',
                        'Upcoming',
                        'navigation/calendar',
                        scheme.tertiary,
                      ),
                      (
                        'active',
                        'Active now',
                        'status/confirmed',
                        scheme.tertiary,
                      ),
                      ('past', 'Completed', 'status/completed', scheme.primary),
                    ])
                      SizedBox(
                        width: width,
                        child: _Metric(
                          label: item.$2,
                          value: (summary[item.$1] ?? 0).toString(),
                          icon: item.$3,
                          color: item.$4,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 24),
            Text('Quick actions', style: text.titleLarge),
            const SizedBox(height: 10),
            const IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Shortcut(
                      label: 'Bookings',
                      icon: 'bookings/ticket',
                      path: '/bookings',
                    ),
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: _Shortcut(
                      label: 'Events',
                      icon: 'navigation/events',
                      path: '/events',
                    ),
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: _Shortcut(
                      label: 'Accounts',
                      icon: 'accounts/link',
                      path: '/accounts',
                    ),
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: _Shortcut(
                      label: 'Calendar',
                      icon: 'navigation/calendar',
                      path: '/calendar',
                    ),
                  ),
                ],
              ),
            ),
            if (accounts.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Account sync', style: text.titleLarge),
              const SizedBox(height: 10),
              for (final account in accounts)
                ListTile(
                  leading: const HubIcon.asset('accounts/email'),
                  title: Text(account['email'] as String),
                  subtitle: Text(
                    account['last_synced_at'] == null
                        ? label(account['status'])
                        : 'Last sync ${dateLabel(account['last_synced_at'])}',
                  ),
                  onTap: () => context.push('/accounts'),
                ).inCard(),
            ],
            if (events.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Upcoming public events', style: text.titleLarge),
              const SizedBox(height: 10),
              for (final event in events)
                ListTile(
                  leading: const HubIcon.asset('navigation/events'),
                  title: Text(event['title'] as String),
                  subtitle: Text(dateLabel(event['start_datetime'])),
                  onTap: () => context.push('/events/${event['id']}'),
                ).inCard(),
            ],
            if ((summary['recent_updates'] as List? ?? []).isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Recent updates', style: text.titleLarge),
              const SizedBox(height: 10),
              for (final item
                  in (summary['recent_updates'] as List).cast<Json>())
                ListTile(
                  title: Text(item['title'] as String),
                  subtitle: Text(label(item['to_status'])),
                  onTap: () => context.push('/bookings/${item['booking_id']}'),
                ).inCard(),
            ],
          ],
        );
      },
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.name, required this.next});
  final String name;
  final Json? next;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final booking = next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Hello, $name', style: theme.textTheme.titleLarge),
        const SizedBox(height: 3),
        Text('Your travel & event overview', style: theme.textTheme.bodySmall),
        const SizedBox(height: 14),
        Material(
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(17),
          color: const Color(0xFF442D3A),
          child: InkWell(
            onTap: () => booking == null
                ? context.push('/accounts')
                : context.push('/bookings/${booking['id']}'),
            child: Stack(
              children: [
                const Positioned.fill(
                  child: Image(
                    image: AssetImage('assets/images/next_trip.jpg'),
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xE51E1420)],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 49, 13, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              booking == null
                                  ? 'Upcoming bookings'
                                  : 'Your Next Trip',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              booking == null
                                  ? 'Connect an email account'
                                  : booking['title'] as String,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            if (booking != null)
                              Text(
                                dateLabel(booking['start_datetime']),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: theme.colorScheme.primary,
                        child: HubSvgIcon(
                          'actions/arrow-right',
                          size: 18,
                          color: theme.colorScheme.onPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label;
  final String value;
  final String icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            HubIcon.asset(icon, accent: color, size: 32),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: text.titleMedium),
                  Text(label, style: text.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.label,
    required this.icon,
    required this.path,
  });
  final String label;
  final String icon;
  final String path;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => path == '/accounts' ? context.push(path) : context.go(path),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            HubIcon.asset(icon, size: 40),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

extension on ListTile {
  /// Bordered card row with the spacing used on Connected Accounts.
  Widget inCard() => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        leading: leading,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
      ),
    ),
  );
}
