import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/remote_view.dart';
import 'booking_bloc.dart';

class BookingsPage extends StatefulWidget {
  const BookingsPage({super.key});

  @override
  State<BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends State<BookingsPage> {
  static const _filters = {
    'upcoming': 'Upcoming',
    'live': 'Active',
    'past': 'Past',
    'cancelled': 'Cancelled',
    'unscheduled': 'Unscheduled',
  };
  final _search = TextEditingController();
  String _timeline = 'upcoming';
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
        'timeline': _timeline,
        ..._advanced,
        if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BookingBloc>().state;
    return Column(
      children: [
        SizedBox(
          height: 47,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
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
              onRefresh: () async {
                final bloc = context.read<BookingBloc>();
                final result = bloc.stream.firstWhere(
                  (value) => !value.loading,
                );
                _load();
                await result;
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (state.rows.isEmpty)
                    const EmptyMessage(
                      'No matching bookings',
                      'Connect an email account to import new bookings, or change your filters.',
                    ),
                  for (final booking in state.rows) BookingCard(booking),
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
    final icon = switch (subcategory) {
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
      dateLabel(booking['start_datetime']),
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/bookings/${booking['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                HubIcon.asset(icon, accent: mutedCategory, size: 39),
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
                          '${subcategory == 'flight' ? 'PNR' : 'Booking'}: $reference',
                          style: theme.textTheme.bodySmall,
                        ),
                      if (review || ['cancelled', 'failed'].contains(status))
                        HubPill(
                          review ? 'Needs verification' : label(status),
                          accent: review ? scheme.secondary : scheme.error,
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
                  const HubSvgIcon('actions/chevron-right', size: 19),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
