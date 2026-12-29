import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/empty_state.dart';
import '../../shared/history_import_watcher.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../../shared/remote_view.dart';
import 'booking_bloc.dart';
import 'travel_updates.dart';

class BookingsPage extends StatefulWidget {
  const BookingsPage({this.initialTimeline = defaultTimeline, super.key});

  /// Tab shown first; `all` lists every booking.
  final String initialTimeline;

  static const defaultTimeline = 'upcoming';

  /// Tab keys accepted from the route (`/bookings?timeline=`).
  static const timelines = {
    'all',
    'upcoming',
    'live',
    'past',
    'cancelled',
    'unscheduled',
  };

  /// API query for a tab: `all` sends no timeline filter.
  static Json queryFor(String timeline) =>
      timeline == 'all' ? const {} : {'timeline': timeline};

  @override
  State<BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends State<BookingsPage> {
  static const _filters = {
    'all': 'All',
    'upcoming': 'Upcoming',
    'live': 'Active',
    'past': 'Past',
    'cancelled': 'Cancelled',
    'unscheduled': 'Unscheduled',
  };
  final _search = TextEditingController();
  late String _timeline = widget.initialTimeline;
  Json _advanced = const {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load({bool append = false}) => context.read<BookingBloc>().add(
    LoadRemote(
      append: append,
      query: {
        ...BookingsPage.queryFor(_timeline),
        ..._advanced,
        if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BookingBloc>().state;
    final page = Column(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final filter in _filters.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.value),
                    selected: _timeline == filter.key,
                    labelStyle: TextStyle(
                      color: _timeline == filter.key
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                    onSelected: (_) {
                      setState(() => _timeline = filter.key);
                      _load();
                    },
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: TextField(
            controller: _search,
            onSubmitted: (_) => _load(),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search bookings…',
              prefixIcon: IconButton(
                onPressed: _load,
                icon: const HubSvgIcon('actions/search'),
                tooltip: 'Search',
              ),
              suffixIcon: IconButton(
                onPressed: _filtersDialog,
                icon: const HubSvgIcon('actions/filter'),
                tooltip: 'More booking filters',
              ),
            ),
          ),
        ),
        Expanded(
          child: RemoteView(
            state: state,
            retry: _load,
            child: () => RefreshIndicator(
              onRefresh: context.read<BookingBloc>().refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (state.rows.isEmpty) Reveal(child: _noBookings()),
                  for (final (index, booking) in state.rows.indexed)
                    Reveal(
                      key: ValueKey(booking['id']),
                      order: index,
                      child: Pressable(child: BookingCard(booking)),
                    ),
                  if (state.error != null) Text(state.error!),
                  if (state.page < state.lastPage)
                    TextButton(
                      onPressed: state.loading
                          ? null
                          : () => _load(append: true),
                      child: Text(state.loading ? 'Loading…' : 'Load more'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    return RefreshOnHistoryImport(
      onUpdate: () {
        final bloc = context.read<BookingBloc>();
        // Reloading after "Load more" would drop the extra pages.
        if (bloc.state.page <= 1) unawaited(bloc.refresh());
      },
      child: Stack(
        children: [
          page,
          Positioned(
            right: 20,
            bottom: 16,
            child: Reveal(
              order: 3,
              child: FloatingActionButton.extended(
                heroTag: 'add-booking',
                onPressed: () async {
                  await context.push('/bookings/new');
                  if (mounted) _load();
                },
                icon: const HubSvgIcon('actions/plus', color: Colors.white),
                label: const Text('Add'),
                foregroundColor: Colors.white,
                backgroundColor: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _noBookings() {
    final filtered = _advanced.isNotEmpty || _search.text.trim().isNotEmpty;
    if (filtered) {
      return HubEmptyState(
        icon: 'bookings/ticket',
        title: 'No bookings found',
        message: 'Nothing matches your search or filters.',
        actionLabel: 'Clear filters',
        onAction: () {
          _search.clear();
          setState(() => _advanced = const {});
          _load();
        },
      );
    }
    return HubEmptyState(
      icon: 'bookings/ticket',
      title: 'No bookings found',
      message: switch (_timeline) {
        'upcoming' => 'You have no upcoming trips or tickets yet.',
        'live' => 'Nothing is happening right now.',
        'past' => 'Completed bookings will show up here.',
        'cancelled' => 'No cancelled bookings. Nice!',
        'unscheduled' => 'Every booking has a date.',
        _ => 'Connect an email account to import your bookings.',
      },
      // Only the unfiltered view points to importing more bookings.
      actionLabel: _timeline == 'all' ? 'Connect email' : null,
      onAction: () => context.push('/accounts'),
    );
  }

  Future<void> _filtersDialog() async {
    final bloc = context.read<BookingBloc>();
    await perform(context, () async {
      final providers = await bloc.providers();
      if (!mounted) return;
      final filters = await showDialog<Json>(
        context: context,
        builder: (_) =>
            _BookingFilters(initial: _advanced, providers: providers),
      );
      if (!mounted || filters == null) return;
      setState(() => _advanced = filters);
      _load();
    });
  }
}

class _BookingFilters extends StatefulWidget {
  const _BookingFilters({required this.initial, required this.providers});
  final Json initial;
  final List<String> providers;

  @override
  State<_BookingFilters> createState() => _BookingFiltersState();
}

class _BookingFiltersState extends State<_BookingFilters> {
  late String? _category = widget.initial['category'] as String?;
  late String? _provider = widget.initial['provider'] as String?;
  late String? _status = widget.initial['status'] as String?;
  late String? _sort = widget.initial['sort'] as String?;
  late DateTime? _from = DateTime.tryParse(
    widget.initial['from'] as String? ?? '',
  );
  late DateTime? _to = DateTime.tryParse(widget.initial['to'] as String? ?? '');

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Booking filters'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dropdown('Provider', _provider, {
            for (final provider in widget.providers) provider: provider,
          }, (value) => _provider = value),
          const SizedBox(height: 10),
          _dropdown('Category', _category, const {
            'travel': 'Travel',
            'accommodation': 'Accommodation',
            'entertainment': 'Entertainment',
            'sports': 'Sports',
            'professional': 'Professional',
            'subscription': 'Subscriptions',
            'other': 'Other',
          }, (value) => _category = value),
          const SizedBox(height: 10),
          _dropdown('Status', _status, {
            for (final value in [
              'confirmed',
              'pending_verification',
              'active',
              'completed',
              'cancelled',
              'modified',
              'refunded',
              'partially_refunded',
              'failed',
              'detected',
              'unknown',
            ])
              value: label(value),
          }, (value) => _status = value),
          const SizedBox(height: 10),
          _dropdown('Sort by', _sort, const {
            'start_asc': 'Earliest start',
            'start_desc': 'Latest start',
            'created_desc': 'Recently added',
          }, (value) => _sort = value),
          ListTile(
            title: Text(
              _from == null ? 'Start date' : DateFormat.yMMMd().format(_from!),
            ),
            onTap: () => _pickDate(start: true),
          ),
          ListTile(
            title: Text(
              _to == null ? 'End date' : DateFormat.yMMMd().format(_to!),
            ),
            onTap: () => _pickDate(start: false),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, <String, dynamic>{}),
        child: const Text('Clear'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, <String, dynamic>{
          if (_provider != null) 'provider': _provider,
          if (_category != null) 'category': _category,
          if (_status != null) 'status': _status,
          if (_sort != null) 'sort': _sort,
          if (_from != null) 'from': DateFormat('yyyy-MM-dd').format(_from!),
          if (_to != null) 'to': DateFormat('yyyy-MM-dd').format(_to!),
        }),
        child: const Text('Apply'),
      ),
    ],
  );

  Widget _dropdown(
    String title,
    String? current,
    Map<String, String> options,
    ValueChanged<String?> select,
  ) => DropdownButtonFormField<String>(
    decoration: InputDecoration(labelText: title),
    initialValue: options.containsKey(current) ? current : null,
    isExpanded: true,
    items: [
      const DropdownMenuItem(child: Text('Any')),
      for (final option in options.entries)
        DropdownMenuItem(value: option.key, child: Text(option.value)),
    ],
    onChanged: (value) => setState(() => select(value)),
  );

  Future<void> _pickDate({required bool start}) async {
    final choice = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: start
          ? _from ?? DateTime.now()
          : _to ?? _from ?? DateTime.now(),
    );
    if (choice == null || !mounted) return;
    setState(() {
      if (start) {
        _from = choice;
        if (_to?.isBefore(choice) ?? false) _to = choice;
      } else {
        _to = choice;
        if (_from?.isAfter(choice) ?? false) _from = choice;
      }
    });
  }
}

class BookingCard extends StatelessWidget {
  const BookingCard(this.booking, {super.key});
  final Json booking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final review = booking['needs_verification'] == true;
    final status = booking['booking_status'];
    final subcategory = booking['subcategory'];
    final subscription = booking['category'] == 'subscription';
    final icon = switch (subcategory) {
      _ when subscription => 'actions/reminder',
      'flight' => 'bookings/flight',
      'hotel' || 'resort' => 'bookings/hotel',
      'train' => 'bookings/train',
      'bus' => 'bookings/bus',
      'car' || 'cab' || 'taxi' => 'bookings/car',
      'movie' => 'bookings/movie',
      'restaurant' => 'bookings/restaurant',
      _ => 'bookings/ticket',
    };
    final mutedCategory = subcategory == 'movie'
        ? const Color(0xFF7A35B2)
        : scheme.primary;
    final providerAndDate = [
      if (booking['provider'] case final String provider) provider,
      if (subscription && booking['start_datetime'] != null)
        'Renews ${dateLabel(booking['start_datetime'])}'
      else if (!subscription)
        dateLabel(booking['start_datetime']),
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/bookings/${booking['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                HubIcon.asset(icon, accent: mutedCategory, size: 46),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        booking['title'] as String,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(providerAndDate, style: theme.textTheme.bodySmall),
                      if (booking['booking_reference']
                          case final String reference)
                        Text(
                          '${subcategory == 'flight'
                              ? 'PNR'
                              : subscription
                              ? 'Subscription'
                              : 'Booking'}: $reference',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (review || ['cancelled', 'failed'].contains(status))
                        HubPill(
                          review ? 'Needs verification' : label(status),
                          accent: review ? scheme.secondary : scheme.error,
                        ),
                      if (travelUpdateBadge(booking) case final String update
                          when !review)
                        HubPill(
                          update,
                          asset: 'actions/notification',
                          accent: travelUpdateColor(context),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                if (subcategory == 'flight')
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: const Image(
                      image: AssetImage('assets/images/next_trip.jpg'),
                      height: 47,
                      width: 55,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                  )
                else
                  const HubSvgIcon('actions/chevron-right', size: 23),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
