import 'dart:async';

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
import 'city_search_field.dart';
import 'nearby_location.dart';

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

  /// State the city list and events are narrowed to (India only).
  String? _state;
  List<String> _states = const [];

  /// Last answer to "where am I?" for the Nearby tab; null until asked.
  NearbyLocation? _location;
  bool _locating = false;
  int _radiusKm = 25;

  static const _radii = [10, 25, 50];

  /// Bumped once the saved event city is known, so the list reloads for it.
  int _savedCityLoaded = 0;

  bool get _nearby => _section == 'nearby';

  @override
  void initState() {
    super.initState();
    unawaited(_useSavedCity());
    unawaited(_loadStates());
  }

  Future<void> _loadStates() async {
    if (_country.isEmpty) {
      setState(() => _states = const []);
      return;
    }
    try {
      final rows = await context.read<BookingApi>().list(
        '/events/states',
        query: {'country': _country},
      );
      if (!mounted) return;
      setState(
        () => _states = [for (final row in rows) row['state'] as String],
      );
    } on ApiFailure {
      // The state box simply stays hidden.
    }
  }

  /// Opens the Nearby tab, asking for the location the first time (or again
  /// after it failed).
  Future<void> _openNearby() async {
    setState(() => _section = 'nearby');
    if (_location is! Located) await _locate();
  }

  Future<void> _locate() async {
    if (_locating) return;
    setState(() => _locating = true);
    final location = await nearbyLocator.current();
    if (!mounted) return;
    setState(() {
      _location = location;
      _locating = false;
    });
  }

  /// Picking a city, state or country means "show me that place", so the
  /// Nearby tab gives way to the usual list.
  void _placeChanged(VoidCallback load) {
    if (_nearby) {
      setState(() => _section = 'trending');
    } else {
      load();
    }
  }

  /// Starts the list in the city chosen in Preferences (or onboarding).
  Future<void> _useSavedCity() async {
    try {
      final preferences = await context.read<BookingApi>().object(
        '/preferences',
      );
      final city = (preferences['event_city'] as String? ?? '').trim();
      if (!mounted || city.isEmpty || _city.text.trim().isNotEmpty) return;
      setState(() {
        _city.text = city;
        _savedCityLoaded++;
      });
    } on ApiFailure {
      // Without it the list simply starts with all cities.
    }
  }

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
      key: ValueKey((
        _section,
        _savedCityLoaded,
        _nearby ? _location : null,
        _nearby ? _radiusKm : null,
      )),
      create: (_) {
        final bloc = EventDiscoveryBloc(api, _section);
        // Nearby waits for the location before asking the server.
        if (!_nearby || _location is Located) {
          bloc.add(LoadRemote(query: _filters()));
        }
        return bloc;
      },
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
                                      setState(() {
                                        _country = value!;
                                        _state = null;
                                        _states = const [];
                                      });
                                      unawaited(_loadStates());
                                      _placeChanged(load);
                                    },
                                  ),
                                ),
                                if (_states.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 3,
                                    child: DropdownButtonFormField<String?>(
                                      key: ValueKey(('state', _country)),
                                      isExpanded: true,
                                      initialValue: _states.contains(_state)
                                          ? _state
                                          : null,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodyLarge,
                                      borderRadius: BorderRadius.circular(14),
                                      decoration: const InputDecoration(),
                                      items: [
                                        const DropdownMenuItem<String?>(
                                          child: Text('All states'),
                                        ),
                                        for (final state in _states)
                                          DropdownMenuItem(
                                            value: state,
                                            child: Text(state),
                                          ),
                                      ],
                                      onChanged: (value) {
                                        // A city from another state would
                                        // match nothing.
                                        _city.clear();
                                        setState(() => _state = value);
                                        _placeChanged(load);
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            CitySearchField(
                              api: api,
                              controller: _city,
                              country: _country,
                              state: _state,
                              onSelected: () => _placeChanged(load),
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
                              ('nearby', 'Nearby', Icons.near_me_rounded),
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
                                  onTap: section.$1 == 'nearby'
                                      ? () => unawaited(_openNearby())
                                      : () => setState(
                                          () => _section = section.$1,
                                        ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (_nearby && _location is! Located)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _NearbyStatus(
                      location: _locating ? null : _location,
                      onRetry: () => unawaited(_locate()),
                      onChooseCity: () => setState(() => _section = 'trending'),
                    ),
                  )
                else if (state.data == null)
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
                        if (_nearby) ...[
                          Text(
                            'Events within $_radiusKm km of you',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final km in _radii)
                                ChoiceChip(
                                  label: Text('$km km'),
                                  selected: _radiusKm == km,
                                  labelStyle: TextStyle(
                                    color: _radiusKm == km
                                        ? theme.colorScheme.onPrimary
                                        : theme.colorScheme.onSurface,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _radiusKm = km),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (state.rows.isEmpty && _nearby)
                          Reveal(
                            child: HubEmptyState(
                              icon: 'navigation/events',
                              title: 'No events nearby yet',
                              message: _radiusKm < _radii.last
                                  ? 'Try a wider distance, or pick a city.'
                                  : 'Pick a city to see events there.',
                              actionLabel: _radiusKm < _radii.last
                                  ? 'Show ${_radii.last} km'
                                  : null,
                              onAction: () =>
                                  setState(() => _radiusKm = _radii.last),
                            ),
                          )
                        else if (state.rows.isEmpty)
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
    if (_location case final Located here when _nearby) ...{
      'lat': here.latitude,
      'lng': here.longitude,
      'radius_km': _radiusKm,
    } else ...{
      if (_country.isNotEmpty) 'country': _country,
      if (_state != null) 'state': _state,
      if (_city.text.trim().isNotEmpty) 'city': _city.text.trim(),
    },
    if (_category != null) 'category': _category,
    if (_query.text.trim().isNotEmpty) 'q': _query.text.trim(),
  };
}

/// What the Nearby tab shows until it knows where the user is: a spinner
/// while locating, then why it could not and how to fix it.
class _NearbyStatus extends StatelessWidget {
  const _NearbyStatus({
    required this.location,
    required this.onRetry,
    required this.onChooseCity,
  });

  /// Null while locating.
  final NearbyLocation? location;
  final VoidCallback onRetry;
  final VoidCallback onChooseCity;

  @override
  Widget build(BuildContext context) {
    final location = this.location;
    if (location == null || location is Located) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('Finding events near you…'),
          ],
        ),
      );
    }
    final (title, message, fixLabel, fix) = switch (location) {
      LocationDenied(forever: true) => (
        'Location is off for Tracely',
        'Allow location in the app settings to see events near you.',
        'Open settings',
        () => unawaited(nearbyLocator.openAppSettings()),
      ),
      LocationDenied() => (
        'Allow location to see nearby events',
        'Tracely uses your approximate location only to find events around you. It is not saved.',
        'Allow location',
        onRetry,
      ),
      LocationOff() => (
        'Turn on location',
        'Your phone\'s location is switched off.',
        'Open location settings',
        () => unawaited(nearbyLocator.openLocationSettings()),
      ),
      _ => (
        'Could not find your location',
        'Check your connection and try again, or pick a city.',
        'Try again',
        onRetry,
      ),
    };
    return Padding(
      // Clear of the floating bottom bar.
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 110),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HubEmptyState(
            icon: 'navigation/events',
            title: title,
            message: message,
            actionLabel: fixLabel,
            onAction: fix,
          ),
          TextButton(
            onPressed: onChooseCity,
            child: const Text('Choose a city instead'),
          ),
        ],
      ),
    );
  }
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

/// "800 m away" / "3.2 km away" for a distance in kilometres.
String _distance(num km) => km < 1
    ? '${(km * 1000).round().clamp(100, 999)} m away'
    : '${km < 10 ? km.toStringAsFixed(1) : km.round()} km away';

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
      if (event['distance_km'] case final num km) _distance(km),
      if (event['venue'] case final String venue) venue,
      if (event['city'] case final String city) city,
    ].join(' · ');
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
                        LinkedText(description),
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
