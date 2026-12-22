import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../core/theme/app_spacing.dart';
import '../../shared/google_review_notice.dart';
import '../../shared/hub_widgets.dart';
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
    final theme = Theme.of(context);
    final calendars = bloc.state.rows;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/calendar');
            }
          },
        ),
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
        onRefresh: bloc.refresh,
        child: () => ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x5,
            AppSpacing.x3,
            AppSpacing.x5,
            AppSpacing.x6,
          ),
          children: [
            if (callback != null) ...[
              HubNotice(
                callback == 'success'
                    ? 'Google Calendar connected.'
                    : 'Google Calendar authorization could not be completed.',
                error: callback != 'success',
              ),
              const SizedBox(height: AppSpacing.x3),
            ],
            FilledButton.tonalIcon(
              onPressed: () => perform(context, () async {
                if (!await confirmGoogleReviewNotice(context)) return;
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
            if (calendars.isNotEmpty) const SizedBox(height: AppSpacing.x4),
            for (final (index, calendar) in calendars.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpacing.listGap),
              Card(
                child: ListTile(
                  contentPadding: AppSpacing.card,
                  title: Text(
                    calendar['name'] as String? ?? 'Google Calendar',
                    style: theme.textTheme.titleSmall,
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.x1),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (calendar['email'] case final String email) ...[
                          Text(email, style: theme.textTheme.bodySmall),
                          const SizedBox(height: AppSpacing.x2),
                        ],
                        Wrap(
                          spacing: AppSpacing.x2,
                          runSpacing: AppSpacing.x1,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            HubPill(
                              label(calendar['status']),
                              accent: calendar['status'] == 'active'
                                  ? theme.colorScheme.tertiary
                                  : null,
                            ),
                            if (calendar['last_synced_at'] != null)
                              Text(
                                dateLabel(calendar['last_synced_at']),
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'Calendar actions',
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
            'Imported calendar entries will be removed from Tracely.',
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
