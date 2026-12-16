import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';

class ReminderBloc extends RemoteBloc {
  ReminderBloc(BookingApi api) : super(api, '/reminders');

  Future<void> schedule(String type, int id, int offset) async {
    await api.request(
      endpoint,
      method: 'POST',
      data: {
        'remindable_type': type,
        'remindable_id': id,
        'offset_minutes': offset,
      },
    );
  }

  Future<void> reschedule(int id, int offset) async {
    await api.request(
      '$endpoint/$id',
      method: 'PUT',
      data: {'offset_minutes': offset},
    );
  }

  Future<void> cancel(int id) async {
    await api.request('$endpoint/$id', method: 'DELETE');
  }
}

class RemindersPage extends StatelessWidget {
  const RemindersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<ReminderBloc>();
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: RemoteView(
        state: bloc.state,
        retry: () => bloc.add(const LoadRemote()),
        onRefresh: bloc.refresh,
        child: () => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (bloc.state.rows.isEmpty)
              const EmptyMessage(
                'No reminders scheduled',
                'Set a reminder from a booking or public event.',
              ),
            for (final reminder in bloc.state.rows)
              ListTile(
                title: Text(dateLabel(reminder['remind_at'])),
                subtitle: Text(
                  '${label(reminder['remindable_type'])} • ${label(reminder['status'])}',
                ),
                trailing: reminder['status'] == 'scheduled'
                    ? PopupMenuButton<String>(
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('Change time'),
                          ),
                          PopupMenuItem(
                            value: 'cancel',
                            child: Text('Cancel reminder'),
                          ),
                        ],
                        onSelected: (action) => _update(
                          context,
                          bloc,
                          reminder['id'] as int,
                          action,
                        ),
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _update(
    BuildContext context,
    ReminderBloc bloc,
    int id,
    String action,
  ) async {
    final offset = action == 'edit' ? await pickReminderOffset(context) : null;
    if (!context.mounted || (action == 'edit' && offset == null)) return;
    await perform(context, () async {
      if (offset == null) {
        await bloc.cancel(id);
      } else {
        await bloc.reschedule(id, offset);
      }
      if (!bloc.isClosed) bloc.add(const LoadRemote());
    });
  }
}

Future<int?> pickReminderOffset(BuildContext context) =>
    showModalBottomSheet<int>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in {
              60: '1 hour before',
              180: '3 hours before',
              1440: '1 day before',
            }.entries)
              ListTile(
                title: Text(option.value),
                onTap: () => Navigator.pop(sheet, option.key),
              ),
          ],
        ),
      ),
    );
