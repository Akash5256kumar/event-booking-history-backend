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
    'live': 'Live',
    'past': 'Past',
    'cancelled': 'Cancelled',
    'unscheduled': 'Unscheduled',
  };
  final _search = TextEditingController();
  String _timeline = 'upcoming';
  String? _category;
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
        if (_category != null) 'category': _category,
        if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BookingBloc>().state;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _search,
            onSubmitted: (_) => _load(),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Search by booking, reference or provider',
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: _load,
                    icon: const Icon(Icons.search),
                    tooltip: 'Search',
                  ),
                  IconButton(
                    onPressed: _filtersDialog,
                    icon: const Icon(Icons.tune),
                    tooltip: 'More booking filters',
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: const [
              DropdownMenuItem(child: Text('All categories')),
              DropdownMenuItem(value: 'travel', child: Text('Travel')),
              DropdownMenuItem(
                value: 'accommodation',
                child: Text('Accommodation'),
              ),
              DropdownMenuItem(
                value: 'entertainment',
                child: Text('Entertainment'),
              ),
              DropdownMenuItem(value: 'sports', child: Text('Sports')),
              DropdownMenuItem(
                value: 'professional',
                child: Text('Professional'),
              ),
              DropdownMenuItem(value: 'other', child: Text('Other')),
            ],
            onChanged: (value) {
              setState(() => _category = value);
              _load();
            },
          ),
        ),
        SizedBox(
          height: 56,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            children: [
              for (final filter in _filters.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.value),
                    selected: _timeline == filter.key,
                    onSelected: (_) {
                      setState(() => _timeline = filter.key);
                      _load();
                    },
                  ),
                ),
            ],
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
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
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
    final color = review
        ? scheme.secondary
        : switch (status) {
            'confirmed' || 'active' => scheme.tertiary,
            'cancelled' || 'failed' => scheme.error,
            _ => scheme.primary,
          };
    final icon = switch (booking['subcategory']) {
      'flight' => Icons.flight_takeoff,
      'hotel' => Icons.hotel_outlined,
      'train' => Icons.train_outlined,
      _ => Icons.confirmation_number_outlined,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/bookings/${booking['id']}'),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    HubIcon(icon, accent: color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            booking['title'] as String,
                            style: theme.textTheme.titleMedium,
                          ),
                          if (booking['provider'] case final String provider)
                            Text(provider, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(),
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      dateLabel(booking['start_datetime']),
                      style: theme.textTheme.bodySmall,
                    ),
                    if (review || status != null)
                      HubPill(
                        review ? 'Needs verification' : label(status),
                        accent: color,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
