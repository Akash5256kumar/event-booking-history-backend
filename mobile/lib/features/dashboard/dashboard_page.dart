import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../core/theme/app_colors.dart';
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
            const SizedBox(height: 22),
            Text('Booking activity', style: text.titleLarge),
            const SizedBox(height: 10),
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
                        'All bookings',
                        Icons.confirmation_number_outlined,
                        scheme.primary,
                      ),
                      (
                        'upcoming',
                        'Upcoming',
                        Icons.calendar_month_outlined,
                        scheme.tertiary,
                      ),
                      ('active', 'Live', Icons.bolt_outlined, scheme.secondary),
                      ('past', 'Past', Icons.history, scheme.primary),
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
            const Row(
              children: [
                Expanded(
                  child: _Shortcut(
                    label: 'Accounts',
                    icon: Icons.link,
                    path: '/accounts',
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: _Shortcut(
                    label: 'Documents',
                    icon: Icons.upload_file_outlined,
                    path: '/documents',
                  ),
                ),
              ],
            ),
            if (accounts.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Account sync', style: text.titleLarge),
              for (final account in accounts)
                ListTile(
                  leading: const HubIcon(Icons.mail_outline),
                  title: Text(account['email'] as String),
                  subtitle: Text(
                    account['last_synced_at'] == null
                        ? label(account['status'])
                        : 'Last sync ${dateLabel(account['last_synced_at'])}',
                  ),
                  onTap: () => context.push('/accounts'),
                ),
            ],
            if (events.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Upcoming public events', style: text.titleLarge),
              for (final event in events)
                ListTile(
                  leading: const HubIcon(Icons.event_outlined),
                  title: Text(event['title'] as String),
                  subtitle: Text(dateLabel(event['start_datetime'])),
                  onTap: () => context.push('/events/${event['id']}'),
                ),
            ],
            if ((summary['recent_updates'] as List? ?? []).isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Recent updates', style: text.titleLarge),
              for (final item
                  in (summary['recent_updates'] as List).cast<Json>())
                ListTile(
                  title: Text(item['title'] as String),
                  subtitle: Text(label(item['to_status'])),
                  onTap: () => context.push('/bookings/${item['booking_id']}'),
                ),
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
    final text = Theme.of(context).textTheme;
    final booking = next;
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.brandGradient),
        child: Stack(
          children: [
            const Positioned(top: -50, right: -35, child: _Ring(size: 180)),
            const Positioned(top: -73, right: -59, child: _Ring(size: 228)),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hello, $name',
                    style: text.headlineMedium?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 16),
                  Material(
                    color: Colors.white.withValues(alpha: .15),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => booking == null
                          ? context.push('/accounts')
                          : context.push('/bookings/${booking['id']}'),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(
                              booking == null
                                  ? Icons.link
                                  : Icons.upcoming_outlined,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    booking == null
                                        ? 'Nothing upcoming'
                                        : 'Next booking',
                                    style: text.labelMedium?.copyWith(
                                      color: const Color(0xFFE8E5FC),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    booking == null
                                        ? 'Connect an email account'
                                        : booking['title'] as String,
                                    style: text.titleMedium?.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (booking != null)
                                    Text(
                                      dateLabel(booking['start_datetime']),
                                      style: text.bodySmall?.copyWith(
                                        color: const Color(0xFFE8E5FC),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
    ),
  );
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
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HubIcon(icon, accent: color, size: 35),
            const SizedBox(height: 5),
            Text(value, style: text.headlineMedium),
            Text(label, style: text.bodySmall),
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
  final IconData icon;
  final String path;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: () => context.push(path),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 7),
        Flexible(child: Text(label)),
      ],
    ),
  );
}
