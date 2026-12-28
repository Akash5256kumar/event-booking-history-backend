import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/empty_state.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../../shared/remote_view.dart';
import '../bookings/booking_details_page.dart';

class EventDiscoveryBloc extends RemoteBloc {
  EventDiscoveryBloc(BookingApi api, String section)
    : super(api, '/events/$section');

  Future<List<Json>> categories() => api.list('/events/categories');
}

class EventDetailsBloc extends RemoteBloc {
  EventDetailsBloc(BookingApi api, int id) : super(api, '/events/$id');
}

class EventsPage extends StatefulWidget {
  const EventsPage({super.key});

  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  final _city = TextEditingController();
  final _query = TextEditingController();
  String _section = 'trending';
  String _country = 'IN';
  String? _category;

  @override
  void dispose() {
    _city.dispose();
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<BookingApi>();
    return BlocProvider(
      key: ValueKey(_section),
      create: (_) =>
          EventDiscoveryBloc(api, _section)..add(LoadRemote(query: _filters())),
      child: BlocBuilder<EventDiscoveryBloc, RemoteState>(
        builder: (context, state) {
          final bloc = context.read<EventDiscoveryBloc>();
          void load({bool append = false}) =>
              bloc.add(LoadRemote(query: _filters(), append: append));
          final theme = Theme.of(context);
          return RefreshIndicator(
            onRefresh: bloc.refresh,
            child: CustomScrollView(
              slivers: [
                // Title, filters and categories scroll away with the list.
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 8, 20, 16),
                        child: Reveal(
                          child: HubHeader(
                            'Discover\nevents',
                            'Find concerts, sports and meetups near you.',
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: _city,
                                    onSubmitted: (_) => load(),
                                    textInputAction: TextInputAction.search,
                                    decoration: const InputDecoration(
                                      hintText: 'City',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: _country,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                    borderRadius: BorderRadius.circular(14),
                                    decoration: const InputDecoration(),
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'IN',
                                        child: Text('India'),
                                      ),
                                      DropdownMenuItem(
                                        value: '',
                                        child: Text('Worldwide'),
                                      ),
                                    ],
                                    onChanged: (value) {
                                      setState(() => _country = value!);
                                      load();
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _query,
                              onSubmitted: (_) => load(),
                              decoration: InputDecoration(
                                hintText: 'Search events, artists, venues…',
                                prefixIcon: const Center(
                                  widthFactor: 1,
                                  child: HubSvgIcon('actions/search'),
                                ),
                                suffixIcon: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      onPressed: load,
                                      icon: const HubSvgIcon('actions/search'),
                                      tooltip: 'Search events',
                                    ),
                                    IconButton(
                                      tooltip: 'Event category',
                                      icon: HubSvgIcon(
                                        'actions/filter',
                                        color: _category == null
                                            ? null
                                            : Theme.of(
                                                context,
                                              ).colorScheme.primary,
                                      ),
                                      onPressed: () => perform(
                                        context,
                                        () async {
                                          final categories = await bloc
                                              .categories();
                                          if (!context.mounted) return;
                                          final value =
                                              await showModalBottomSheet<
                                                String
                                              >(
                                                context: context,
                                                builder: (sheet) => SafeArea(
                                                  child: ListView(
                                                    children: [
                                                      ListTile(
                                                        title: const Text(
                                                          'All categories',
                                                        ),
                                                        onTap: () =>
                                                            Navigator.pop(
                                                              sheet,
                                                              '',
                                                            ),
                                                      ),
                                                      for (final category
                                                          in categories)
                                                        ListTile(
                                                          title: Text(
                                                            category['name']
                                                                as String,
                                                          ),
                                                          onTap: () =>
                                                              Navigator.pop(
                                                                sheet,
                                                                category['slug']
                                                                    as String,
                                                              ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                          if (!mounted || value == null) return;
                                          setState(
                                            () => _category = value.isEmpty
                                                ? null
                                                : value,
                                          );
                                          load();
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        // Grows with the label so large system text never clips.
                        height: 72 + MediaQuery.textScalerOf(context).scale(16),
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                          children: [
                            for (final item in [
                              (
                                null,
                                'All',
                                Theme.of(context).colorScheme.primary,
                              ),
                              ('music', 'Music', const Color(0xFFAF275A)),
                              ('sports', 'Sports', const Color(0xFF0F8A6A)),
                              ('business', 'Business', const Color(0xFF7339A5)),
                              ('technology', 'Tech', const Color(0xFF2563EB)),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: _CategoryTile(
                                  label: item.$2,
                                  icon: _eventIcon(item.$1),
                                  color: item.$3,
                                  selected: _category == item.$1,
                                  onTap: () {
                                    setState(() => _category = item.$1);
                                    load();
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                // Section chips hide while scrolling down and slide back in on
                // the first scroll up, like YouTube's chip bar.
                SliverFloatingHeader(
                  child: ColoredBox(
                    color: theme.scaffoldBackgroundColor,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: SizedBox(
                        height: 52,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                          children: [
                            for (final section in const [
                              (
                                'trending',
                                'Trending',
                                Icons.local_fire_department_rounded,
                              ),
                              ('upcoming', 'Upcoming', Icons.event_rounded),
                              (
                                'recommended',
                                'For you',
                                Icons.auto_awesome_rounded,
                              ),
                              (
                                'new',
                                'Newly announced',
                                Icons.fiber_new_rounded,
                              ),
                              (
                                'professional',
                                'Professional',
                                Icons.work_outline_rounded,
                              ),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _SectionPill(
                                  label: section.$2,
                                  icon: section.$3,
                                  selected: _section == section.$1,
                                  onTap: () =>
                                      setState(() => _section = section.$1),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (state.data == null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: RemoteView(
                      state: state,
                      retry: load,
                      child: () => const SizedBox.shrink(),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    sliver: SliverList.list(
                      children: [
                        if (state.rows.isEmpty)
                          Reveal(
                            child: _NoEvents(
                              onReset:
                                  _category == null &&
                                      _city.text.trim().isEmpty &&
                                      _query.text.trim().isEmpty
                                  ? null
                                  : () {
                                      _city.clear();
                                      _query.clear();
                                      setState(() => _category = null);
                                      load();
                                    },
                            ),
                          ),
                        for (final (index, event) in state.rows.indexed)
                          Reveal(
                            order: index,
                            child: Pressable(child: EventCard(event)),
                          ),
                        if (state.error != null) Text(state.error!),
                        if (state.page < state.lastPage)
                          TextButton(
                            onPressed: state.loading
                                ? null
                                : () => load(append: true),
                            child: const Text('Load more'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Json _filters() => {
    if (_country.isNotEmpty) 'country': _country,
    if (_category != null) 'category': _category,
    if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
    if (_query.text.trim().isNotEmpty) 'q': _query.text.trim(),
  };
}

String _eventIcon(Object? category) => switch (category) {
  'concerts' => 'events/concert',
  'music' => 'events/music',
  'sports' => 'events/sports',
  'business' || 'conferences' => 'events/conference',
  'workshops' => 'events/workshop',
  'exhibitions' => 'events/exhibition',
  'food' => 'bookings/restaurant',
  _ => 'navigation/events',
};

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Pressable(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(minWidth: 66),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected ? null : scheme.surface,
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color.lerp(color, Colors.white, .18)!, color],
                )
              : null,
          border: Border.all(
            color: selected
                ? Colors.transparent
                : scheme.outlineVariant.withValues(alpha: .6),
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? color.withValues(alpha: .38)
                  : const Color(0x142A1A14),
              blurRadius: selected ? 16 : 10,
              offset: Offset(0, selected ? 7 : 4),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected
                        ? Colors.white.withValues(alpha: .22)
                        : Color.alphaBlend(
                            color.withValues(alpha: .12),
                            scheme.surface,
                          ),
                  ),
                  child: Center(
                    child: HubSvgIcon(
                      icon,
                      size: 17,
                      color: selected ? Colors.white : color,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: selected ? Colors.white : scheme.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionPill extends StatelessWidget {
  const _SectionPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(50),
            color: selected ? null : scheme.surface,
            gradient: selected
                ? LinearGradient(
                    colors: [
                      Color.lerp(scheme.primary, Colors.white, .2)!,
                      scheme.primary,
                    ],
                  )
                : null,
            border: Border.all(
              color: selected
                  ? Colors.transparent
                  : scheme.outlineVariant.withValues(alpha: .7),
            ),
            boxShadow: [
              BoxShadow(
                color: selected
                    ? scheme.primary.withValues(alpha: .32)
                    : const Color(0x0F2A1A14),
                blurRadius: selected ? 12 : 6,
                offset: Offset(0, selected ? 5 : 2),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(50),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 17, color: foreground),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: selected ? foreground : scheme.onSurface,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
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
}

class _NoEvents extends StatelessWidget {
  const _NoEvents({required this.onReset});

  /// Clears city, search and category; null when nothing is filtered.
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) => HubEmptyState(
    icon: 'navigation/events',
    title: 'No events found',
    message: onReset == null
        ? 'Nothing here yet. Try another section or check back soon.'
        : 'Try another city, category or search term.',
    actionLabel: 'Clear filters',
    onAction: onReset,
  );
}

/// Event card with cover image, date badge, category, time and place. Used on
/// the Events tab and on Home.
class EventCard extends StatelessWidget {
  const EventCard(this.event, {super.key});
  final Json event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final category = event['category'] as Json?;
    final start = DateTime.tryParse(
      event['start_datetime']?.toString() ?? '',
    )?.toLocal();
    final place = [
      if (event['venue'] case final String venue) venue,
      if (event['city'] case final String city) city,
    ].join(', ');
    final muted = scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/events/${event['id']}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 156,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _EventCover(
                      event: event,
                      height: 156,
                      fallback: _CoverFallback(
                        icon: _eventIcon(category?['slug']),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x66000000)],
                        ),
                      ),
                    ),
                    if (start != null)
                      Positioned(left: 12, top: 12, child: _DateBadge(start)),
                    if (category?['name'] case final String name)
                      Positioned(
                        right: 12,
                        top: 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .45),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Text(
                              name,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event['title'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          _InfoLine(
                            icon: 'actions/clock',
                            text: dateLabel(event['start_datetime']),
                            color: muted,
                          ),
                          if (place.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            _InfoLine(
                              icon: 'actions/location',
                              text: place,
                              color: muted,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primary,
                        boxShadow: [
                          BoxShadow(
                            color: scheme.primary.withValues(alpha: .4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Center(
                        child: HubSvgIcon(
                          'actions/arrow-right',
                          size: 19,
                          color: scheme.onPrimary,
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
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.text,
    required this.color,
  });

  final String icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      HubSvgIcon(icon, size: 15, color: color),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}

class _DateBadge extends StatelessWidget {
  const _DateBadge(this.date);
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 50,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            DateFormat('MMM').format(date).toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          Text(
            '${date.day}',
            style: theme.textTheme.titleLarge?.copyWith(
              color: const Color(0xFF0F172A),
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback({required this.icon});
  final String icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(scheme.primary, Colors.white, .25)!,
            const Color(0xFF7A2E0E),
          ],
        ),
      ),
      child: Center(
        child: HubSvgIcon(
          icon,
          size: 64,
          color: Colors.white.withValues(alpha: .85),
        ),
      ),
    );
  }
}

class _EventCover extends StatelessWidget {
  const _EventCover({
    required this.event,
    required this.height,
    this.fallback = const SizedBox.shrink(),
  });

  final Json event;
  final double height;

  /// Shown when the event has no image and no stock cover fits it.
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final category = event['category'] as Json?;
    final placeholder = ['concerts', 'music'].contains(category?['slug'])
        ? Image.asset(
            'assets/images/concert_cover.jpg',
            width: double.infinity,
            height: height,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          )
        : fallback;
    final url = event['image_url'];
    if (url is! String || url.isEmpty) return placeholder;
    return Image.network(
      url,
      width: double.infinity,
      height: height,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}

class EventDetailsPage extends StatelessWidget {
  const EventDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<EventDetailsBloc>();
    final theme = Theme.of(context);
    final event = bloc.state.record;
    final url = event?['registration_url'] as String?;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Event details'),
        actions: [
          if (url != null && url.isNotEmpty)
            IconButton(
              tooltip: 'Open event website',
              onPressed: () => openWebLink(context, url),
              icon: const Icon(Icons.open_in_new),
            ),
        ],
      ),
      body: RemoteView(
        state: bloc.state,
        retry: () => bloc.add(const LoadRemote()),
        onRefresh: bloc.refresh,
        child: () {
          final event = bloc.state.record!;
          final source = event['source'] as Json?;
          final booking = event['user_booking'] as Json?;
          final category = event['category'] as Json?;
          final price = [
            event['currency'],
            event['ticket_price'],
            if (event['ticket_price_max'] != null)
              '– ${event['ticket_price_max']}',
          ].whereType<String>().join(' ');

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: _EventCover(event: event, height: 178),
              ),
              const SizedBox(height: 12),
              Text(
                event['title'] as String,
                style: theme.textTheme.headlineMedium,
              ),
              if (category?['name'] case final String name) ...[
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerLeft, child: HubPill(name)),
              ],
              const SizedBox(height: 10),
              _EventInfo(
                icon: const HubSvgIcon('navigation/calendar'),
                title: dateLabel(event['start_datetime']),
                subtitle: label(event['event_status']),
              ),
              if (event['venue'] case final String venue)
                _EventInfo(
                  icon: const HubSvgIcon('actions/location'),
                  title: venue,
                  subtitle: [
                    event['address'],
                    event['city'],
                    event['state'],
                    event['country'],
                  ].whereType<String>().join(', '),
                ),
              if (event['organizer'] case final String organizer)
                _EventInfo(
                  icon: const Icon(Icons.people_outline),
                  title: organizer,
                ),
              if (source?['provider'] case final String provider)
                _EventInfo(
                  icon: const HubSvgIcon('bookings/ticket'),
                  title: label(provider),
                  subtitle: event['last_verified_at'] == null
                      ? null
                      : 'Verified ${dateLabel(event['last_verified_at'])}',
                ),
              if (event['ticket_price'] != null || url != null) ...[
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: event['ticket_price'] == null
                          ? const SizedBox.shrink()
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Starting from',
                                  style: theme.textTheme.bodySmall,
                                ),
                                Text(price, style: theme.textTheme.titleLarge),
                              ],
                            ),
                    ),
                    if (url != null && url.isNotEmpty)
                      FilledButton.icon(
                        onPressed: () => openWebLink(context, url),
                        icon: const Icon(Icons.open_in_new, size: 20),
                        label: const Text('Book Tickets'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (event['description'] case final String description)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('About Event', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(description),
                      ],
                    ),
                  ),
                ),
              if (booking != null)
                TextButton(
                  onPressed: () =>
                      context.push('/bookings/${booking['booking_id']}'),
                  child: const Text('View your confirmed booking'),
                ),
              if (event['event_status'] == 'scheduled') ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () =>
                      addReminder(context, 'event', event['id'] as int),
                  child: const Text('Set event reminder'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _EventInfo extends StatelessWidget {
  const _EventInfo({required this.icon, required this.title, this.subtitle});

  final Widget icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: IconTheme.merge(
        data: IconThemeData(size: 24, color: theme.colorScheme.primary),
        child: icon,
      ),
      title: Text(title),
      subtitle: subtitle == null || subtitle!.isEmpty ? null : Text(subtitle!),
    );
  }
}
