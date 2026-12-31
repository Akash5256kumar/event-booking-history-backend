import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/network/booking_api.dart';
import '../../core/theme/app_colors.dart';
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

        final rows = _day == null
            ? state.rows
            : state.rows
                  .where(
                    (item) => _coversDay(
                      item,
                      DateTime(_month.year, _month.month, _day!),
                    ),
                  )
                  .toList();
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
                              const SizedBox(height: 6),
                              _MonthGrid(
                                month: _month,
                                items: state.rows,
                                selectedDay: _day,
                                onSelect: (day) => setState(
                                  () => _day = day == _day ? null : day,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const _Legend(),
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
                                accent: _kindColor(context, item['kind']),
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

/// Local calendar days an item spans, from its start to its end (inclusive).
bool _coversDay(Json item, DateTime day) {
  final start = DateTime.tryParse('${item['start']}')?.toLocal();
  if (start == null) return false;
  final end = DateTime.tryParse('${item['end']}')?.toLocal();
  final first = DateTime(start.year, start.month, start.day);
  var last = end == null || end.isBefore(start)
      ? first
      : DateTime(end.year, end.month, end.day);
  // Something ending exactly at midnight does not occupy the next day.
  if (end != null && last.isAfter(first) && end == last) {
    last = last.subtract(const Duration(days: 1));
  }
  return !day.isBefore(first) && !day.isAfter(last);
}

Color _kindColor(BuildContext context, Object? kind) => switch (kind) {
  'booking' => Theme.of(context).colorScheme.primary,
  'event' => AppColors.categoryConcert,
  _ => AppColors.categoryConference,
};

/// Google Calendar style month: each day shows coloured chips with the titles
/// of what is on, so busy days stand out at a glance.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.items,
    required this.selectedDay,
    required this.onSelect,
  });

  static const _maxChips = 2;

  final DateTime month;
  final List<Json> items;
  final int? selectedDay;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final leading = month.weekday % 7;
    final now = DateTime.now();
    final cells = <Widget>[
      for (var i = 0; i < leading; i++) const SizedBox.shrink(),
      for (var day = 1; day <= days; day++)
        Builder(
          builder: (context) {
            final date = DateTime(month.year, month.month, day);
            final onDay = items.where((item) => _coversDay(item, date)).toList()
              ..sort((a, b) {
                // Bookings first: they are the person's own plans.
                final rank = (a['kind'] == 'booking' ? 0 : 1).compareTo(
                  b['kind'] == 'booking' ? 0 : 1,
                );
                return rank != 0
                    ? rank
                    : '${a['start']}'.compareTo('${b['start']}');
              });
            final selected = day == selectedDay;
            final today =
                date.year == now.year &&
                date.month == now.month &&
                date.day == now.day;
            final busy = onDay.isNotEmpty;
            return Semantics(
              button: true,
              selected: selected,
              label:
                  '${DateFormat.MMMMd().format(date)}, '
                  '${busy ? '${onDay.length} scheduled' : 'nothing scheduled'}',
              child: InkWell(
                onTap: () => onSelect(day),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.all(1.5),
                  padding: const EdgeInsets.fromLTRB(2, 4, 2, 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: selected
                        ? scheme.primary.withValues(alpha: .14)
                        : busy
                        ? scheme.primary.withValues(alpha: .05)
                        : null,
                    border: selected
                        ? Border.all(color: scheme.primary, width: 1.4)
                        : null,
                  ),
                  // Clipped, never overflowing: with large text fewer chips show.
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      maxHeight: double.infinity,
                      child: Column(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: today ? scheme.primary : null,
                            ),
                            child: Text(
                              '$day',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: today || busy
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: today ? scheme.onPrimary : null,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          for (final item in onDay.take(_maxChips))
                            _DayChip(
                              '${item['title']}',
                              _kindColor(context, item['kind']),
                            ),
                          if (onDay.length > _maxChips)
                            Text(
                              '+${onDay.length - _maxChips}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: .6,
      children: cells,
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip(this.title, this.color);

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 2),
    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.clip,
      softWrap: false,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 8.5,
        height: 1.15,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final (kind, name) in const [
          ('booking', 'Bookings'),
          ('event', 'Events'),
          ('calendar_entry', 'Calendar'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _kindColor(context, kind),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 5),
              Text(name, style: style),
            ],
          ),
      ],
    );
  }
}
