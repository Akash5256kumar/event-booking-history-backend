import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../shared/history_import_watcher.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import '../authentication/authentication_bloc.dart';
import '../connected_accounts/mailbox_sync_card.dart';
import '../event_discovery/events_page.dart';

class DashboardBloc extends RemoteBloc {
  DashboardBloc(BookingApi api) : super(api, '/bookings/summary');

  @override
  Future<Json> fetch(Json query) async {
    final result = await Future.wait([
      api.object(endpoint),
      _upcomingEvents(),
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

  /// A few upcoming events in the saved event city, or across India when no
  /// city is saved or it has none.
  Future<List<Json>> _upcomingEvents() async {
    const query = {'country': 'IN', 'per_page': 3};
    String? city;
    try {
      city = (await api.object('/preferences'))['event_city'] as String?;
    } on ApiFailure {
      city = null;
    }
    if (city != null && city.trim().isNotEmpty) {
      final local = await api.list(
        '/events/upcoming',
        query: {...query, 'city': city.trim()},
      );
      if (local.isNotEmpty) return local;
    }
    return api.list('/events/upcoming', query: query);
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<DashboardBloc>();
    final user = context.watch<AuthenticationBloc>().state.user;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    final page = RemoteView(
      state: bloc.state,
      retry: () => bloc.add(const LoadRemote()),
      onRefresh: bloc.refresh,
      child: () {
        final summary = bloc.state.record!;
        final next = summary['next_booking'] as Json?;
        final events = (summary['public_events'] as List).cast<Json>();
        final accounts = (summary['accounts'] as List)
            .cast<Json>()
            .where((account) => account['status'] != 'disconnected')
            .toList();
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Reveal(
              child: _Overview(
                name: (user?['name'] as String?) ?? 'there',
                next: next,
                hasMailbox: accounts.isNotEmpty,
              ),
            ),
            if (accounts.isNotEmpty) ...[
              const SizedBox(height: 20),
              Reveal(
                order: 1,
                child: Row(
                  children: [
                    Expanded(child: Text('Email sync', style: text.titleLarge)),
                    TextButton(
                      onPressed: () => context.push('/accounts'),
                      child: const Text('Manage'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              for (final account in accounts)
                Reveal(
                  key: ValueKey('mailbox-${account['id']}'),
                  order: 1,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MailboxSyncCard(account),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            _DashboardGrid(
              minColumnWidth: 162,
              children: [
                for (final (index, item) in [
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
                  ('active', 'Active now', 'status/confirmed', scheme.tertiary),
                  ('past', 'Completed', 'status/completed', scheme.primary),
                ].indexed)
                  _Metric(
                    order: index + 1,
                    label: item.$2,
                    value: (summary[item.$1] ?? 0).toString(),
                    icon: item.$3,
                    color: item.$4,
                    onTap: () => context.go(
                      '/bookings?timeline=${switch (item.$1) {
                        'total' => 'all',
                        'active' => 'live',
                        final other => other,
                      }}',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Reveal(
              order: 5,
              child: Text('Quick actions', style: text.titleLarge),
            ),
            const SizedBox(height: 12),
            _DashboardGrid(
              minColumnWidth: 76,
              children: Reveal.staggered(start: 5, const [
                _Shortcut(
                  label: 'Add booking',
                  icon: 'actions/plus',
                  path: '/bookings/new',
                ),
                _Shortcut(
                  label: 'Events',
                  icon: 'navigation/events',
                  path: '/events',
                ),
                _Shortcut(
                  label: 'Accounts',
                  icon: 'accounts/link',
                  path: '/accounts',
                ),
                _Shortcut(
                  label: 'Calendar',
                  icon: 'navigation/calendar',
                  path: '/calendar',
                ),
              ]),
            ),
            if (events.isNotEmpty) ...[
              const SizedBox(height: 24),
              Reveal(
                order: 8,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Upcoming public events',
                        style: text.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/events'),
                      child: const Text('See all'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              for (final event in events)
                Reveal(
                  key: ValueKey(event['id']),
                  order: 8,
                  child: Pressable(child: EventCard(event)),
                ),
            ],
            if ((summary['recent_updates'] as List? ?? []).isNotEmpty) ...[
              const SizedBox(height: 24),
              Reveal(
                order: 8,
                child: Text('Recent updates', style: text.titleLarge),
              ),
              const SizedBox(height: 10),
              for (final item
                  in (summary['recent_updates'] as List).cast<Json>())
                Reveal(
                  key: ValueKey('${item['booking_id']}-${item['changed_at']}'),
                  order: 8,
                  child: Pressable(child: _UpdateCard(item)),
                ),
            ],
          ],
        );
      },
    );
    return RefreshOnHistoryImport(
      onUpdate: () => unawaited(bloc.refresh()),
      child: page,
    );
  }
}

class _DashboardGrid extends StatelessWidget {
  const _DashboardGrid({required this.minColumnWidth, required this.children});

  final double minColumnWidth;
  final List<Widget> children;
  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            constraints.maxWidth >= 4 * minColumnWidth * textScale + 3 * _gap
            ? 4
            : 2;
        return Column(
          children: [
            for (var start = 0; start < children.length; start += columns) ...[
              if (start > 0) const SizedBox(height: _gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (offset, item)
                        in children.skip(start).take(columns).indexed) ...[
                      if (offset > 0) const SizedBox(width: _gap),
                      Expanded(child: item),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.name,
    required this.next,
    required this.hasMailbox,
  });
  final String name;
  final Json? next;

  /// Whether an email account is connected; without one the card asks to
  /// connect it, otherwise it says there is no upcoming booking yet.
  final bool hasMailbox;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final booking = next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Hello, $name', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 3),
        Text('Your travel & event overview', style: theme.textTheme.bodySmall),
        const SizedBox(height: 14),
        Pressable(
          scale: .98,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(21),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x401E1420),
                  blurRadius: 28,
                  offset: Offset(0, 14),
                ),
              ],
            ),
            child: Material(
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(21),
              color: const Color(0xFF442D3A),
              child: InkWell(
                onTap: () => booking == null
                    ? context.push(hasMailbox ? '/bookings' : '/accounts')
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
                      padding: const EdgeInsets.fromLTRB(17, 52, 16, 17),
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
                                      ? hasMailbox
                                            ? 'No upcoming bookings yet'
                                            : 'Connect an email account'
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
                          DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: .55,
                                  ),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 22,
                              backgroundColor: theme.colorScheme.primary,
                              child: HubSvgIcon(
                                'actions/arrow-right',
                                size: 23,
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.order,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final int order;
  final String label;
  final String value;
  final String icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Reveal(
      order: order,
      child: Pressable(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  HubIcon.asset(icon, accent: color, size: 40),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        switch (int.tryParse(value)) {
                          final int number => CountUp(
                            number,
                            style: text.titleLarge,
                          ),
                          null => Text(value, style: text.titleLarge),
                        },
                        Text(label, style: text.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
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
  Widget build(BuildContext context) => Pressable(
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => path == '/accounts' || path == '/bookings/new'
            ? context.push(path)
            : context.go(path),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              HubIcon.asset(icon, size: 46),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard(this.item);
  final Json item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = item['to_status'] as String?;
    final (statusIcon, tone) = _statusStyle(status, scheme);
    final provider = item['provider'] as String?;
    final updated = timeAgo(item['changed_at']);
    final muted = scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/bookings/${item['booking_id']}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
            child: Row(
              children: [
                HubIcon.asset(_bookingIcon(item), accent: tone),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['title'] as String,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      if (provider != null && provider.isNotEmpty)
                        Text(
                          provider,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          HubSvgIcon('actions/clock', size: 15, color: muted),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              dateLabel(item['start_datetime']),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          HubPill(
                            label(status),
                            accent: tone,
                            asset: statusIcon,
                          ),
                          if (updated.isNotEmpty)
                            Text(
                              updated == 'now'
                                  ? 'Updated just now'
                                  : 'Updated $updated ago',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: muted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      scheme.primary.withValues(alpha: .1),
                      scheme.surface,
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: HubSvgIcon(
                      'actions/chevron-right',
                      size: 18,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _bookingIcon(Json item) => switch (item['subcategory']) {
    _ when item['category'] == 'subscription' => 'actions/reminder',
    'flight' => 'bookings/flight',
    'train' => 'bookings/train',
    'bus' => 'bookings/bus',
    'car' || 'cab' || 'taxi' => 'bookings/car',
    'hotel' => 'bookings/hotel',
    'movie' => 'bookings/movie',
    'restaurant' => 'bookings/restaurant',
    _ => 'bookings/ticket',
  };

  static (String, Color) _statusStyle(String? status, ColorScheme scheme) =>
      switch (status) {
        'confirmed' => ('status/confirmed', scheme.tertiary),
        'completed' => ('status/completed', scheme.tertiary),
        'active' => ('status/confirmed', const Color(0xFF2563EB)),
        'cancelled' || 'failed' => ('status/cancelled', scheme.error),
        'modified' ||
        'refunded' ||
        'partially_refunded' => ('status/pending', const Color(0xFFD97706)),
        _ => ('status/pending', const Color(0xFFB7791F)),
      };
}
