import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../shared/google_review_notice.dart';
import '../../shared/history_import_watcher.dart';
import '../../shared/hub_notice.dart';
import '../../shared/hub_widgets.dart';

import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import '../bookings/booking_details_page.dart';
import '../authentication/authentication_bloc.dart';
import 'connected_accounts_bloc.dart';

class ConnectedAccountsPage extends StatelessWidget {
  const ConnectedAccountsPage({super.key, this.callback});
  final String? callback;

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<ConnectedAccountsBloc>();
    final theme = Theme.of(context);
    final page = BlocConsumer<AccountSyncBloc, RemoteState>(
      listener: (context, state) {
        if (state.error != null) showMessage(context, state.error!);
        if (!state.loading && state.error == null) {
          accounts.add(const LoadRemote(keepData: true));
        }
      },
      builder: (context, sync) {
        final actions = context.read<AccountSyncBloc>();
        return Scaffold(
          appBar: AppBar(
            leading: BackButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(
                    context
                                .read<AuthenticationBloc>()
                                .state
                                .user?['onboarding_completed'] ==
                            false
                        ? '/onboarding?email=1'
                        : '/home',
                  );
                }
              },
            ),
            actions: [
              IconButton(
                onPressed: () => accounts.add(const LoadRemote()),
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh accounts',
              ),
            ],
          ),
          body: SafeArea(
            child: RemoteView(
              state: accounts.state,
              retry: () => accounts.add(const LoadRemote()),
              onRefresh: accounts.refresh,
              child: () => ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  if (sync.loading) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                  ],
                  if (callback != null) ...[
                    HubNotice(
                      callback == 'success'
                          ? 'Email account connected.'
                          : 'The email account could not be connected. Try again.',
                      error: callback != 'success',
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    'Connect your\nemail accounts',
                    style: theme.textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Track new bookings automatically from your email.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 18),
                  for (final provider in [
                    (
                      'gmail',
                      'Connect Gmail',
                      const Color(0xFFDA4138),
                      'Sync bookings, tickets and reservations',
                    ),
                    (
                      'outlook',
                      'Connect Outlook',
                      const Color(0xFF1466BD),
                      'Sync your Microsoft email account',
                    ),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          leading: HubSvgIcon(
                            'accounts/${provider.$1}',
                            color: provider.$3,
                            size: 32,
                          ),
                          title: Text(
                            provider.$2,
                            style: theme.textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            provider.$4,
                            style: theme.textTheme.bodySmall,
                          ),
                          trailing: HubSvgIcon(
                            'actions/plus',
                            color: theme.colorScheme.primary,
                          ),
                          onTap: sync.loading
                              ? null
                              : () => _authorize(
                                  context,
                                  actions,
                                  '${provider.$1}/connect',
                                  google: provider.$1 == 'gmail',
                                ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: const Icon(Icons.shield_outlined),
                    subtitle: Text(
                      'We check new inbox emails for bookings. You can also choose a date range to import older bookings.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('Your mailboxes', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 10),
                  if (accounts.state.rows.isEmpty)
                    const EmptyMessage(
                      'No connected accounts',
                      'Choose an email provider to get started.',
                    ),
                  for (final account in accounts.state.rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _accountCard(
                        context,
                        account,
                        actions,
                        busy: sync.loading,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
    return RefreshOnHistoryImport(
      onUpdate: () => unawaited(accounts.refresh()),
      child: page,
    );
  }

  Widget _accountCard(
    BuildContext context,
    Json account,
    AccountSyncBloc actions, {
    required bool busy,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = account['status'];
    final provider = account['provider'];
    final id = account['id'] as int;
    final active = ['active', 'error'].contains(status);
    final canImportHistory = active && account['sync_enabled'] == true;
    final history = account['latest_history_sync'] as Json?;
    final canPause = active || status == 'paused';
    final canReconnect = [
      'disconnected',
      'reauth_required',
      'error',
    ].contains(status);
    final color = status == 'active'
        ? scheme.tertiary
        : status == 'error'
        ? scheme.error
        : scheme.secondary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                HubIcon.asset(
                  switch (provider) {
                    'gmail' => 'accounts/gmail',
                    'outlook' => 'accounts/outlook',
                    _ => 'accounts/email',
                  },
                  accent: provider == 'gmail'
                      ? scheme.secondary
                      : scheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label(provider), style: theme.textTheme.labelLarge),
                      Text(
                        account['email'] as String,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (canPause || canReconnect || status != 'disconnected')
                  PopupMenuButton<String>(
                    enabled: !busy,
                    tooltip: 'Mailbox actions',
                    onSelected: (value) async {
                      switch (value) {
                        case 'disconnect':
                          await _disconnect(context, actions, id);
                        case 'reconnect':
                          await _authorize(
                            context,
                            actions,
                            '$id/reconnect',
                            google: provider == 'gmail',
                          );
                        default:
                          await actions.run('$id/$value');
                      }
                    },
                    itemBuilder: (_) => [
                      if (canPause)
                        PopupMenuItem(
                          value: account['sync_enabled'] == true
                              ? 'pause'
                              : 'resume',
                          child: Text(
                            account['sync_enabled'] == true
                                ? 'Pause sync'
                                : 'Resume sync',
                          ),
                        ),
                      if (canReconnect)
                        const PopupMenuItem(
                          value: 'reconnect',
                          child: Text('Reconnect'),
                        ),
                      if (status != 'disconnected')
                        const PopupMenuItem(
                          value: 'disconnect',
                          child: Text('Disconnect'),
                        ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 13),
            Wrap(
              spacing: 7,
              runSpacing: 6,
              children: [
                HubPill(
                  label(status),
                  accent: color,
                  asset: status == 'active' ? 'status/confirmed' : null,
                ),
                if (account['is_sandbox'] == true)
                  const HubPill('Sandbox', icon: Icons.science_outlined),
              ],
            ),
            if (account['last_synced_at'] != null) ...[
              const SizedBox(height: 12),
              Text(
                'Last sync ${dateLabel(account['last_synced_at'])}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (account['last_sync_message'] case final String message)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(message, style: theme.textTheme.bodySmall),
              ),
            if (history != null) ...[
              const SizedBox(height: 10),
              _HistoryStatus(history),
            ],
            if (active) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (canImportHistory)
                    FilledButton.tonalIcon(
                      onPressed: busy
                          ? null
                          : () => _importHistory(context, actions, id),
                      icon: const HubSvgIcon('actions/clock', size: 21),
                      label: const Text('Sync email history'),
                    ),
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () async {
                            final result = await actions.run('$id/sync');
                            if (context.mounted && result?['queued'] == true) {
                              showMessage(
                                context,
                                'Sync requested. Refresh to see the latest result.',
                              );
                            }
                          },
                    icon: const Icon(Icons.sync, size: 21),
                    label: const Text('Sync now'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _importHistory(
    BuildContext context,
    AccountSyncBloc actions,
    int id,
  ) async {
    final period = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Sync email history',
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text(
                'Import bookings from inbox emails received in the selected dates. Dates use your profile time zone.',
              ),
              const SizedBox(height: 10),
              for (final (label, preset) in const [
                ('Last 7 days', 'last_7_days'),
                ('Last 30 days', 'last_30_days'),
              ])
                ListTile(
                  leading: const HubIcon.asset('actions/clock'),
                  title: Text(label),
                  subtitle: const Text('Includes today'),
                  onTap: () => Navigator.pop(sheet, preset),
                ),
              ListTile(
                leading: const HubIcon.asset('navigation/calendar'),
                title: const Text('Custom date range'),
                onTap: () => Navigator.pop(sheet, 'custom'),
              ),
            ],
          ),
        ),
      ),
    );
    if (period == null || !context.mounted) return;

    final data = <String, Object>{'period': period};
    if (period == 'custom') {
      final today = DateUtils.dateOnly(DateTime.now());
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1970),
        lastDate: today,
        helpText: 'Select email dates',
        saveText: 'Sync history',
      );
      if (range == null || !context.mounted) return;

      data['start_date'] = _calendarDate(range.start);
      data['end_date'] = _calendarDate(range.end);
    }

    final result = await actions.run('$id/sync-history', data: data);
    if (context.mounted && result?['queued'] == true) {
      unawaited(context.read<HistoryImportWatcher?>()?.check(justQueued: true));
      await showHubNotice(
        context,
        icon: 'accounts/email',
        title: 'We are processing your emails',
        message:
            'Your email history is being checked for bookings. This can take a few minutes, depending on how many emails you have.',
        points: const [
          (
            icon: 'actions/notification',
            text:
                'We will send you a notification and an email as soon as it is done.',
          ),
          (
            icon: 'bookings/ticket',
            text: 'New bookings will appear in your Bookings tab on their own.',
          ),
          (
            icon: 'actions/clock',
            text: 'You can keep using the app or close it in the meantime.',
          ),
        ],
      );
    }
  }

  String _calendarDate(DateTime date) =>
      date.toIso8601String().split('T').first;

  Future<void> _authorize(
    BuildContext context,
    AccountSyncBloc actions,
    String path, {
    bool google = false,
  }) async {
    if (google && !await confirmGoogleReviewNotice(context)) return;
    if (!context.mounted) return;
    final result = await actions.run(path);
    if (!context.mounted) return;
    if (result?['authorization_url'] case final String url) {
      await openWebLink(context, url);
    }
  }

  Future<void> _disconnect(
    BuildContext context,
    AccountSyncBloc actions,
    int id,
  ) async {
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Disconnect this account?'),
        content: const Text(
          'Choose whether to keep bookings imported from this mailbox.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep bookings'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove imported data'),
          ),
        ],
      ),
    );
    if (choice != null) {
      await actions.run('$id', method: 'DELETE', data: {'delete_data': choice});
    }
  }
}

/// Shows where the latest email history import is: still working, finished
/// (with how many bookings were added) or failed.
class _HistoryStatus extends StatelessWidget {
  const _HistoryStatus(this.history);

  final Json history;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final added = (history['bookings_created'] as num? ?? 0).toInt();
    final seen = (history['messages_seen'] as num? ?? 0).toInt();
    final checked = (history['messages_checked'] as num? ?? 0).toInt().clamp(
      0,
      seen,
    );
    final found = '$added ${added == 1 ? 'booking' : 'bookings'} found';
    final processing = HistoryImportWatcher.isRunning(history);
    final (icon, color, title, message) = switch (history['status']) {
      'failed' => (
        'status/cancelled',
        scheme.error,
        'History import failed',
        'Something went wrong. Please try again.',
      ),
      _ when !processing => (
        'status/completed',
        scheme.tertiary,
        'Email history is ready',
        added == 0
            ? 'No new bookings were found.'
            : '$added new ${added == 1 ? 'booking was' : 'bookings were'} added.',
      ),
      _ when seen == 0 => (
        'actions/clock',
        scheme.primary,
        'Looking for your emails…',
        'This can take a few minutes. We will notify you when it is done.',
      ),
      _ when checked >= seen => (
        'actions/clock',
        scheme.primary,
        'Reading booking details…',
        '$seen of $seen emails checked · $found',
      ),
      _ => (
        'actions/clock',
        scheme.primary,
        'Processing your email history…',
        '$checked of $seen emails checked · $found',
      ),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: .18)),
      ),
      child: Row(
        children: [
          HubSvgIcon(icon, size: 22, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(color: color),
                ),
                const SizedBox(height: 2),
                Text(message, style: theme.textTheme.bodySmall),
                if (processing && seen > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: checked / seen),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, value, _) => LinearProgressIndicator(
                        value: value,
                        minHeight: 6,
                        color: color,
                        backgroundColor: color.withValues(alpha: .14),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
