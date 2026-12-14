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
  String _section = 'upcoming';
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
                padding: const EdgeInsets.all(12),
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
                        labelText: 'Search events',
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: load,
                              icon: const Icon(Icons.search),
                              tooltip: 'Search events',
                            ),
                            IconButton(
                              tooltip: 'Event category',
                              icon: Icon(
                                _category == null
                                    ? Icons.filter_list
                                    : Icons.filter_alt,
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
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final section in {
                      'upcoming': 'Upcoming',
                      'trending': 'Trending',
                      'recommended': 'For you',
                      'new': 'Newly announced',
                      'professional': 'Professional',
                    }.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          selected: _section == section.key,
                          label: Text(section.value),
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
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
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
              if (event['image_url'] case final String image)
                Image.network(
                  image,
                  height: 132,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    HubIcon(
                      Icons.event_available_outlined,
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
                    const Icon(Icons.chevron_right),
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

class EventDetailsPage extends StatelessWidget {
  const EventDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<EventDetailsBloc>();
    return Scaffold(
      appBar: AppBar(title: const Text('Event details')),
      body: RemoteView(
        state: bloc.state,
        retry: () => bloc.add(const LoadRemote()),
        child: () {
          final event = bloc.state.record!;
          final source = event['source'] as Json?;
          final booking = event['user_booking'] as Json?;
          final category = event['category'] as Json?;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (event['image_url'] case final String image)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.network(
                    image,
                    height: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                event['title'] as String,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              if (category?['name'] case final String name)
                Text(name, style: Theme.of(context).textTheme.labelLarge),
              ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(dateLabel(event['start_datetime'])),
                subtitle: Text(label(event['event_status'])),
              ),
              if (event['venue'] case final String venue)
                ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: Text(venue),
                  subtitle: Text(
                    [
                      event['address'],
                      event['city'],
                      event['state'],
                      event['country'],
                    ].whereType<String>().join(', '),
                  ),
                ),
              if (event['organizer'] case final String organizer)
                ListTile(
                  leading: const Icon(Icons.people_outline),
                  title: Text(organizer),
                  subtitle: const Text('Organizer'),
                ),
              if (event['ticket_price'] case final String price)
                ListTile(
                  leading: const Icon(Icons.sell_outlined),
                  title: Text(
                    [
                      event['currency'],
                      price,
                      if (event['ticket_price_max'] != null)
                        '– ${event['ticket_price_max']}',
                    ].whereType<String>().join(' '),
                  ),
                ),
              if (event['description'] case final String description)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(description),
                ),
              Text(
                [
                  source?['provider'],
                  if (event['last_verified_at'] != null)
                    'Verified ${dateLabel(event['last_verified_at'])}',
                ].whereType<String>().join(' • '),
              ),
              const SizedBox(height: 12),
              if (booking != null)
                TextButton(
                  onPressed: () =>
                      context.push('/bookings/${booking['booking_id']}'),
                  child: const Text('View your confirmed booking'),
                ),
              if (event['registration_url'] case final String url)
                FilledButton(
                  onPressed: () => openWebLink(context, url),
                  child: const Text('Open registration'),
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
