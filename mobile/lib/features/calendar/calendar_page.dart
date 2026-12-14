import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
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
                Text(
                  DateFormat.yMMMM().format(_month),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                IconButton(
                  onPressed: () => changeMonth(1),
                  icon: const Icon(Icons.chevron_right),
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
                child: () => ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_monthView) ...[
                      Row(
                        children: [
                          for (final weekday in const [
                            'M',
                            'T',
                            'W',
                            'T',
                            'F',
                            'S',
                            'S',
                          ])
                            Expanded(child: Center(child: Text(weekday))),
                        ],
                      ),
                      GridView.count(
                        crossAxisCount: 7,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: 1.2,
                        children: [
                          for (var empty = 1; empty < _month.weekday; empty++)
                            const SizedBox.shrink(),
                          for (var day = 1; day <= days; day++)
                            Center(
                              child: ChoiceChip(
                                label: Text('$day'),
                                selected: day == _day,
                                onSelected: (select) =>
                                    setState(() => _day = select ? day : null),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (rows.isEmpty)
                      const EmptyMessage(
                        'Nothing scheduled',
                        'Bookings and public events appear here when they have dates.',
                      ),
                    for (final item in rows)
                      ListTile(
                        leading: Icon(
                          item['kind'] == 'booking'
                              ? Icons.confirmation_number_outlined
                              : Icons.event_outlined,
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
