import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import '../bookings/booking_details_page.dart';

class CalendarsBloc extends RemoteBloc {
  CalendarsBloc(BookingApi api) : super(api, '/calendars');
}

class CalendarsPage extends StatelessWidget {
  const CalendarsPage({this.callback, super.key});
  final String? callback;

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<CalendarsBloc>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connected calendars'),
        actions: [
          IconButton(
            onPressed: () => bloc.add(const LoadRemote()),
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh calendars',
          ),
        ],
      ),
      body: RemoteView(
        state: bloc.state,
        retry: () => bloc.add(const LoadRemote()),
        child: () => ListView(
          padding: const EdgeInsets.all(18),
          children: [
            if (callback != null)
              Text(
                callback == 'success'
                    ? 'Google Calendar connected.'
                    : 'Google Calendar authorization could not be completed.',
              ),
            FilledButton.tonalIcon(
              onPressed: () => perform(context, () async {
                final result = await bloc.api.object(
                  '/calendars/google/connect',
                  method: 'POST',
                );
                if (context.mounted) {
                  await openWebLink(
                    context,
                    result['authorization_url'] as String,
                  );
                }
              }),
              icon: const Icon(Icons.calendar_month_outlined),
              label: const Text('Connect Google Calendar'),
            ),
            for (final calendar in bloc.state.rows)
              Card(
                child: ListTile(
                  title: Text(calendar['name'] as String? ?? 'Google Calendar'),
                  subtitle: Text(
                    [
                      calendar['email'],
                      label(calendar['status']),
                      if (calendar['last_synced_at'] != null)
                        dateLabel(calendar['last_synced_at']),
                    ].whereType<String>().join(' • '),
                  ),
                  trailing: PopupMenuButton<String>(
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'sync', child: Text('Sync now')),
                      PopupMenuItem(
                        value: 'disconnect',
                        child: Text('Disconnect'),
                      ),
                    ],
                    onSelected: (action) =>
                        _action(context, bloc, calendar['id'] as int, action),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _action(
    BuildContext context,
    CalendarsBloc bloc,
    int id,
    String action,
  ) async {
    if (action == 'disconnect') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Disconnect Google Calendar?'),
          content: const Text(
            'Imported calendar entries will be removed from Booking Hub.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Keep'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Disconnect'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    await perform(context, () async {
      await bloc.api.request(
        '/calendars/$id${action == 'sync' ? '/sync' : ''}',
        method: action == 'sync' ? 'POST' : 'DELETE',
      );
      if (!bloc.isClosed) bloc.add(const LoadRemote());
      if (context.mounted && action == 'sync') {
        showMessage(context, 'Calendar sync requested.');
      }
    });
  }
}
