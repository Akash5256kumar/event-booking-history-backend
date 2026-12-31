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

  /// Whether a mailbox is connected; null until known. Decides whether the
  /// empty list asks to connect an email or says bookings are on their way.
  bool? _hasMailbox;

  @override
  void initState() {
    super.initState();
    unawaited(_checkMailboxes());
  }

  Future<void> _checkMailboxes() async {
    try {
      final response = await context.read<BookingApi>().request(
        '/connected-accounts',
      );
      final accounts = (response['data'] as List? ?? const []).cast<Json>();
      if (!mounted) return;
      setState(
        () => _hasMailbox = accounts.any(
          (account) => account['status'] != 'disconnected',
        ),
      );
    } on ApiFailure {
      // Keep the neutral empty state; it is only a hint.
    }
  }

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
                icon: Badge(
                  isLabelVisible: _BookingFilters.activeCount(_advanced) > 0,
                  label: Text('${_BookingFilters.activeCount(_advanced)}'),
                  child: const HubSvgIcon('actions/filter'),
                ),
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
        _ => switch (_hasMailbox) {
          true =>
            'Bookings from your connected email will show up here as they arrive.',
          false => 'Connect an email account to import your bookings.',
          null => 'Your bookings will show up here.',
        },
      },
      // Only the unfiltered view, with no mailbox yet, asks to connect one.
      actionLabel: _timeline == 'all' && _hasMailbox == false
          ? 'Connect email'
          : null,
      onAction: () async {
        await context.push('/accounts');
        if (mounted) unawaited(_checkMailboxes());
      },
    );
  }

  Future<void> _filtersDialog() async {
    final bloc = context.read<BookingBloc>();
    await perform(context, () async {
      final providers = await bloc.providers();
      if (!mounted) return;
      final filters = await showModalBottomSheet<Json>(
        context: context,
        isScrollControlled: true,
        useRootNavigator: true,
        builder: (_) => _BookingFilters(
          initial: _advanced,
          providers: providers,
          timeline: _timeline,
        ),
      );
      if (!mounted || filters == null) return;
      setState(() => _advanced = filters);
      _load();
    });
  }
}

/// Bottom sheet for the filters beyond the timeline tabs: category, order,
/// dates and (when there is a choice) provider. Pops the chosen query, `{}`
/// for "Clear all", or null when dismissed.
class _BookingFilters extends StatefulWidget {
  const _BookingFilters({
    required this.initial,
    required this.providers,
    required this.timeline,
  });
  final Json initial;
  final List<String> providers;
  final String timeline;

  /// Order the list uses when no sort is chosen; mirrors the server.
  static String defaultSort(String timeline) =>
      timeline == 'past' ? 'start_desc' : 'start_asc';

  /// How many filters [query] applies, for the badge on the filter button.
  /// The order is not a filter, so it is not counted.
  static int activeCount(Json query) =>
      ['category', 'provider', 'from'].where(query.containsKey).length;

  static const categories = {
    'travel': 'Travel',
    'accommodation': 'Stays',
    'entertainment': 'Events',
    'sports': 'Sports',
    'professional': 'Work',
    'subscription': 'Subscriptions',
    'other': 'Other',
  };

  static const sorts = {
    'start_asc': 'Soonest first',
    'start_desc': 'Latest first',
    'created_desc': 'Recently added',
  };

  @override
  State<_BookingFilters> createState() => _BookingFiltersState();
}

class _BookingFiltersState extends State<_BookingFilters> {
  late String? _category = widget.initial['category'] as String?;
  late String? _provider = widget.initial['provider'] as String?;
  late String _sort =
      widget.initial['sort'] as String? ??
      _BookingFilters.defaultSort(widget.timeline);
  late DateTimeRange? _dates = _initialDates();

  DateTimeRange? _initialDates() {
    final from = DateTime.tryParse(widget.initial['from'] as String? ?? '');
    final to = DateTime.tryParse(widget.initial['to'] as String? ?? '');
    return from == null ? null : DateTimeRange(start: from, end: to ?? from);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dates = _dates;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Filter bookings', style: theme.textTheme.titleLarge),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _heading('Category'),
                    _chips<String?>(
                      {null: 'All', ..._BookingFilters.categories},
                      _category,
                      (value) => _category = value,
                    ),
                    _heading('Order'),
                    _chips<String>(
                      _BookingFilters.sorts,
                      _sort,
                      (value) => _sort = value,
                    ),
                    _heading('Dates'),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _pickDates,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          prefixIcon: const Padding(
                            padding: EdgeInsets.all(12),
                            child: HubSvgIcon('navigation/calendar'),
                          ),
                          suffixIcon: dates == null
                              ? null
                              : IconButton(
                                  tooltip: 'Clear dates',
                                  icon: const Icon(Icons.close),
                                  onPressed: () =>
                                      setState(() => _dates = null),
                                ),
                        ),
                        child: Text(
                          dates == null ? 'Any date' : _rangeLabel(dates),
                          style: dates == null
                              ? theme.textTheme.bodyLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                )
                              : theme.textTheme.bodyLarge,
                        ),
                      ),
                    ),
                    if (widget.providers.length > 1) ...[
                      _heading('Provider'),
                      DropdownButtonFormField<String>(
                        initialValue: widget.providers.contains(_provider)
                            ? _provider
                            : null,
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem(child: Text('Any provider')),
                          for (final provider in widget.providers)
                            DropdownMenuItem(
                              value: provider,
                              child: Text(provider),
                            ),
                        ],
                        onChanged: (value) => setState(() => _provider = value),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        Navigator.pop(context, <String, dynamic>{}),
                    child: const Text('Clear all'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, _query()),
                    child: const Text('Show results'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Json _query() {
    final dates = _dates;
    final format = DateFormat('yyyy-MM-dd');
    return {
      if (_category != null) 'category': _category,
      if (_provider != null && widget.providers.contains(_provider))
        'provider': _provider,
      if (_sort != _BookingFilters.defaultSort(widget.timeline)) 'sort': _sort,
      if (dates != null) 'from': format.format(dates.start),
      if (dates != null) 'to': format.format(dates.end),
    };
  }

  static String _rangeLabel(DateTimeRange range) {
    final format = DateFormat.yMMMd();
    return DateUtils.isSameDay(range.start, range.end)
        ? format.format(range.start)
        : '${format.format(range.start)} – ${format.format(range.end)}';
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _chips<T>(Map<T, String> options, T current, ValueChanged<T> select) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options.entries)
          ChoiceChip(
            label: Text(option.value),
            selected: option.key == current,
            labelStyle: TextStyle(
              color: option.key == current
                  ? scheme.onPrimary
                  : scheme.onSurface,
            ),
            onSelected: (_) => setState(() => select(option.key)),
          ),
      ],
    );
  }

  Future<void> _pickDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _dates,
      helpText: 'Booking dates',
      saveText: 'Done',
    );
    if (range != null && mounted) setState(() => _dates = range);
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
