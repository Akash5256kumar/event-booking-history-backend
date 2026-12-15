import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';

class NotificationBloc extends RemoteBloc {
  NotificationBloc(BookingApi api) : super(api, '/notifications');
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<NotificationBloc>();
    final state = bloc.state;
    final theme = Theme.of(context);
    final unread = state.rows.where((item) => item['read_at'] == null).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            onPressed: () => context.push('/reminders'),
            icon: const HubSvgIcon('actions/reminder'),
            tooltip: 'Reminders',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RemoteView(
        state: state,
        retry: () => bloc.add(const LoadRemote()),
        child: () => RefreshIndicator(
          onRefresh: () async {
            final done = bloc.stream.firstWhere((value) => !value.loading);
            bloc.add(const LoadRemote());
            await done;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              Reveal(
                child: Text(
                  'Booking updates, reminders and account alerts.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 14),
              if (state.rows.isEmpty)
                const Reveal(order: 1, child: _AllCaughtUp())
              else ...[
                Reveal(
                  order: 1,
                  child: Row(
                    children: [
                      HubPill(
                        unread == 0 ? 'All read' : '$unread unread',
                        accent: unread == 0
                            ? theme.colorScheme.tertiary
                            : theme.colorScheme.primary,
                        asset: unread == 0
                            ? 'status/completed'
                            : 'actions/notification',
                      ),
                      const Spacer(),
                      if (unread > 0)
                        TextButton(
                          onPressed: () => perform(context, () async {
                            await bloc.api.request(
                              '/notifications/read-all',
                              method: 'POST',
                            );
                            if (!bloc.isClosed) bloc.add(const LoadRemote());
                          }),
                          child: const Text('Mark all read'),
                        ),
                    ],
                  ),
                ),
                for (final (index, entry) in _grouped(state.rows).indexed)
                  switch (entry) {
                    final String heading => Reveal(
                      order: index + 2,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(2, 18, 0, 10),
                        child: Text(
                          heading.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    ),
                    final Json item => Reveal(
                      order: index + 2,
                      child: Pressable(
                        child: _NotificationCard(
                          item,
                          onTap: () => _open(context, bloc, item),
                        ),
                      ),
                    ),
                    _ => const SizedBox.shrink(),
                  },
              ],
              if (state.page < state.lastPage)
                TextButton(
                  onPressed: state.loading
                      ? null
                      : () => bloc.add(const LoadRemote(append: true)),
                  child: const Text('Load more'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Rows interleaved with "Today" / "Yesterday" / "Earlier" headings.
  static List<Object> _grouped(List<Json> rows) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String bucket(Json item) {
      final created = DateTime.tryParse(
        item['created_at']?.toString() ?? '',
      )?.toLocal();
      if (created == null) return 'Earlier';
      final day = DateTime(created.year, created.month, created.day);
      if (day == today) return 'Today';
      if (today.difference(day).inDays == 1) return 'Yesterday';
      return 'Earlier';
    }

    final result = <Object>[];
    String? current;
    for (final item in rows) {
      final heading = bucket(item);
      if (heading != current) result.add(current = heading);
      result.add(item);
    }
    return result;
  }

  static Future<void> _open(
    BuildContext context,
    NotificationBloc bloc,
    Json item,
  ) => perform(context, () async {
    if (item['read_at'] == null) {
      await bloc.api.request(
        '/notifications/${item['id']}/read',
        method: 'PUT',
      );
      if (!bloc.isClosed) bloc.add(const LoadRemote());
    }
    final data = item['data'] as Json?;
    final route = data?['route'];
    if (context.mounted && route is String) {
      final path = notificationPath(route);
      if (path != null && path != '/notifications') {
        await context.push(path);
      }
    }
  });
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard(this.item, {required this.onTap});

  final Json item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final unread = item['read_at'] == null;
    final (icon, accent) = _style(item['type'], scheme);
    final body = item['body'] as String?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        color: unread
            ? Color.alphaBlend(
                scheme.primary.withValues(alpha: .045),
                scheme.surface,
              )
            : null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HubIcon.asset(icon, accent: accent, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item['title'] as String,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: unread
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            timeAgo(item['created_at']),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (unread) ...[
                            const SizedBox(width: 6),
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: scheme.primary.withValues(alpha: .5),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (body != null && body.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 8),
                      HubPill(_typeLabel(item['type']), accent: accent),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static (String, Color) _style(Object? type, ColorScheme scheme) =>
      switch (type) {
        'booking_detected' => ('bookings/ticket', scheme.primary),
        'booking_modified' => ('status/pending', const Color(0xFFB7791F)),
        'booking_cancelled' => ('status/cancelled', scheme.error),
        'booking_reminder' => ('actions/reminder', scheme.tertiary),
        'event_reminder' => ('actions/reminder', const Color(0xFF7A35B2)),
        'event_recommended' => ('navigation/events', const Color(0xFF7A35B2)),
        'sync_failed' => ('accounts/email', scheme.error),
        'account_reauth_required' => ('accounts/link', scheme.error),
        _ => ('actions/notification', scheme.primary),
      };

  static String _typeLabel(Object? type) => switch (type) {
    'booking_detected' => 'New booking',
    'booking_modified' => 'Booking changed',
    'booking_cancelled' => 'Cancelled',
    'booking_reminder' => 'Booking reminder',
    'event_reminder' => 'Event reminder',
    'event_recommended' => 'For you',
    'sync_failed' => 'Sync issue',
    'account_reauth_required' => 'Action needed',
    _ => 'Update',
  };
}

class _AllCaughtUp extends StatelessWidget {
  const _AllCaughtUp();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 80),
      child: Column(
        children: [
          const HubIcon.asset('actions/notification', size: 92),
          const SizedBox(height: 18),
          Text('You’re all caught up', style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            'Booking updates, sync alerts and reminders will appear here.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String? notificationPath(String route) {
  if (RegExp(r'^/accounts(/[0-9]+)?$').hasMatch(route)) return '/accounts';
  if (route == '/calendars') return route;
  if (RegExp(r'^/(bookings|events)/[0-9]+$').hasMatch(route) ||
      route == '/notifications') {
    return route;
  }
  return null;
}
