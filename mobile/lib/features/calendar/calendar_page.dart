import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../../shared/remote_view.dart';

class CalendarBloc extends RemoteBloc {
  CalendarBloc(BookingApi api) : super(api, '/calendar');
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  final _format = DateFormat('yyyy-MM-dd');
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int? _day;
  bool _monthView = true;

  Json _query() => {
    'from': _format.format(_month),
    'to': _format.format(DateTime(_month.year, _month.month + 1, 0)),
  };

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) =>
        CalendarBloc(context.read<BookingApi>())
          ..add(LoadRemote(query: _query())),
    child: BlocBuilder<CalendarBloc, RemoteState>(
      builder: (context, state) {
        final bloc = context.read<CalendarBloc>();
        void changeMonth(int delta) {
          setState(() {
            _month = DateTime(_month.year, _month.month + delta);
            _day = null;
          });
          bloc.add(LoadRemote(query: _query()));
        }

        final rows = state.rows
            .where(
              (item) =>
                  _day == null ||
                  DateTime.tryParse(item['start'] as String)?.toLocal().day ==
                      _day,
            )
            .toList();
        final days = DateTime(_month.year, _month.month + 1, 0).day;
        return Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => changeMonth(-1),
                  icon: const Icon(Icons.chevron_left),
                  tooltip: 'Previous month',
                ),
                Expanded(
                  child: Text(
                    DateFormat.yMMMM().format(_month),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => changeMonth(1),
                  icon: const HubSvgIcon('actions/chevron-right'),
                  tooltip: 'Next month',
                ),
              ],
            ),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Month')),
                ButtonSegment(value: false, label: Text('Agenda')),
              ],
              selected: {_monthView},
              onSelectionChanged: (value) => setState(() {
                _monthView = value.single;
                _day = null;
              }),
            ),
            Expanded(
              child: RemoteView(
                state: state,
                retry: () => bloc.add(LoadRemote(query: _query())),
                onRefresh: bloc.refresh,
                child: () => ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    if (_monthView)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  for (final weekday in const [
                                    'Sun',
                                    'Mon',
                                    'Tue',
                                    'Wed',
                                    'Thu',
                                    'Fri',
                                    'Sat',
                                  ])
                                    Expanded(
                                      child: Center(
                                        child: Text(
                                          weekday,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelMedium,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              GridView.count(
                                crossAxisCount: 7,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                childAspectRatio: 1.2,
                                children: [
                                  for (
                                    var empty = 0;
                                    empty < _month.weekday % 7;
                                    empty++
                                  )
                                    const SizedBox.shrink(),
                                  for (var day = 1; day <= days; day++)
                                    Center(
                                      child: SizedBox.square(
                                        dimension: 40,
                                        child: IconButton(
                                          tooltip: 'Select day $day',
                                          style: IconButton.styleFrom(
                                            backgroundColor: day == _day
                                                ? Theme.of(
                                                    context,
                                                  ).colorScheme.primary
                                                : null,
                                            foregroundColor: day == _day
                                                ? Theme.of(
                                                    context,
                                                  ).colorScheme.onPrimary
                                                : null,
                                          ),
                                          onPressed: () => setState(
                                            () =>
                                                _day = day == _day ? null : day,
                                          ),
                                          icon: Text('$day'),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 22),
                    Text(
                      _day == null
                          ? 'Agenda'
                          : DateFormat.yMMMd().format(
                              DateTime(_month.year, _month.month, _day!),
                            ),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    if (rows.isEmpty)
                      const EmptyMessage(
                        'Nothing scheduled',
                        'Bookings and public events appear here when they have dates.',
                      ),
                    for (final (index, item) in rows.indexed)
                      Reveal(
                        order: index,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Card(
                            child: ListTile(
                              leading: HubIcon.asset(
                                item['kind'] == 'booking'
                                    ? 'bookings/ticket'
                                    : 'navigation/events',
                              ),
                              title: Text(item['title'] as String),
                              subtitle: Text(
                                '${label(item['kind'])} • ${dateLabel(item['start'])}',
                              ),
                              onTap: switch (item['kind']) {
                                'booking' => () => context.push(
                                  '/bookings/${item['id']}',
                                ),
                                'event' => () => context.push(
                                  '/events/${item['id']}',
                                ),
                                _ => null,
                              },
                            ),
                          ),
                        ),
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
