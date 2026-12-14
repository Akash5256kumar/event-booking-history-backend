import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';

import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import '../bookings/booking_details_page.dart';
import 'connected_accounts_bloc.dart';

class ConnectedAccountsPage extends StatelessWidget {
  const ConnectedAccountsPage({super.key, this.callback});
  final String? callback;

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<ConnectedAccountsBloc>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return BlocConsumer<AccountSyncBloc, RemoteState>(
      listener: (context, state) {
        if (state.error != null) showMessage(context, state.error!);
        if (!state.loading && state.error == null) {
          accounts.add(const LoadRemote());
        }
      },
      builder: (context, sync) {
        final actions = context.read<AccountSyncBloc>();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Connected accounts'),
            leading: BackButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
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
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Add a mailbox',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Import new bookings from Gmail or Outlook.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final provider in [
                                ('gmail', 'Gmail', Icons.mail_outline),
                                ('outlook', 'Outlook', Icons.inbox_outlined),
                              ])
                                FilledButton.icon(
                                  onPressed: sync.loading
                                      ? null
                                      : () => _authorize(
                                          context,
                                          actions,
                                          '${provider.$1}/connect',
                                        ),
                                  icon: Icon(provider.$3, size: 18),
                                  label: Text(provider.$2),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text('Your mailboxes', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 10),
                  if (accounts.state.rows.isEmpty)
                    const Card(
                      child: EmptyMessage(
                        'No connected accounts',
                        'Choose an email provider to get started.',
                      ),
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
                HubIcon(
                  provider == 'gmail'
                      ? Icons.mail_outline
                      : Icons.inbox_outlined,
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
                          await _authorize(context, actions, '$id/reconnect');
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
                  icon: status == 'active' ? Icons.check_circle_outline : null,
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
            if (active) ...[
              const SizedBox(height: 10),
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
                icon: const Icon(Icons.sync, size: 18),
                label: const Text('Sync now'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _authorize(
    BuildContext context,
    AccountSyncBloc actions,
    String path,
  ) async {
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
