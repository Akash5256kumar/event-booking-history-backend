import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/hub_widgets.dart';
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
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _city,
                            onSubmitted: (_) => load(),
                            decoration: const InputDecoration(
                              labelText: 'City',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<String>(
                          value: _country,
                          items: const [
                            DropdownMenuItem(value: 'IN', child: Text('India')),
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
                                    : Theme.of(context).colorScheme.primary,
                              ),
                              onPressed: () => perform(context, () async {
                                final categories = await bloc.categories();
                                if (!context.mounted) return;
                                final value =
                                    await showModalBottomSheet<String>(
                                      context: context,
                                      builder: (sheet) => SafeArea(
                                        child: ListView(
                                          children: [
                                            ListTile(
                                              title: const Text(
                                                'All categories',
                                              ),
                                              onTap: () =>
                                                  Navigator.pop(sheet, ''),
                                            ),
                                            for (final category in categories)
                                              ListTile(
                                                title: Text(
                                                  category['name'] as String,
                                                ),
                                                onTap: () => Navigator.pop(
                                                  sheet,
                                                  category['slug'] as String,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                if (!mounted || value == null) return;
                                setState(
                                  () =>
                                      _category = value.isEmpty ? null : value,
                                );
                                load();
                              }),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final item in [
                      (null, 'All', Theme.of(context).colorScheme.primary),
                      ('music', 'Music', const Color(0xFFAF275A)),
                      (
                        'sports',
                        'Sports',
                        Theme.of(context).colorScheme.primary,
                      ),
                      ('business', 'Business', const Color(0xFF7339A5)),
                      ('technology', 'Tech', const Color(0xFF6539AC)),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 9),
                        child: Material(
                          color: _category == item.$1
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setState(() => _category = item.$1);
                              load();
                            },
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 72),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 9,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  HubIcon.asset(
                                    _eventIcon(item.$1),
                                    accent: item.$3,
                                    size: 42,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.$2,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 3, 20, 0),
                child: Row(
                  children: [
                    for (final section in {
                      'trending': 'Trending',
                      'upcoming': 'Upcoming',
                      'recommended': 'For you',
                      'new': 'Newly announced',
                      'professional': 'Professional',
                    }.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          selected: _section == section.key,
                          label: Text(section.value),
                          labelStyle: TextStyle(
                            color: _section == section.key
                                ? Theme.of(context).colorScheme.onPrimary
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                          onSelected: (_) =>
                              setState(() => _section = section.key),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: RemoteView(
                  state: state,
                  retry: load,
                  child: () => ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    children: [
                      if (state.rows.isEmpty)
                        const EmptyMessage(
                          'No events found',
                          'Try another city or search term.',
                        ),
                      for (final event in state.rows) _EventCard(event),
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
              ),
            ],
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

class _EventCard extends StatelessWidget {
  const _EventCard(this.event);
  final Json event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = event['category'] as Json?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/events/${event['id']}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _EventCover(event: event, height: 144),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    HubIcon.asset(
                      _eventIcon(category?['slug']),
                      accent: theme.colorScheme.tertiary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (category?['name'] case final String name)
                            Text(
                              name,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.tertiary,
                              ),
                            ),
                          Text(
                            event['title'] as String,
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            [
                              dateLabel(event['start_datetime']),
                              if (event['city'] case final String city) city,
                            ].join(' • '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const HubSvgIcon('actions/chevron-right'),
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

class _EventCover extends StatelessWidget {
  const _EventCover({required this.event, required this.height});

  final Json event;
  final double height;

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
        : const SizedBox.shrink();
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
              if (event['event_status'] == 'scheduled')
                OutlinedButton(
                  onPressed: () =>
                      addReminder(context, 'event', event['id'] as int),
                  child: const Text('Set event reminder'),
                ),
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
