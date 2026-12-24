import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/constants/app_config.dart';
import '../../core/network/booking_api.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/history_import_watcher.dart';
import '../../shared/hub_button.dart';
import '../../shared/hub_widgets.dart';

/// Offers to connect Gmail right after someone signs in with Google, so their
/// bookings show up without a separate setup step.
///
/// It runs once per mailbox: when the signed-in Google account is already
/// connected, nothing is shown. Saying "Not now" or declining on Google's
/// screen keeps the person signed in; they can connect later from
/// Profile > Connected Accounts.
class GmailLoginConnect {
  GmailLoginConnect({
    required this.api,
    required this.imports,
    required this.navigator,
    required this.messenger,
  });

  static const scopes = [
    'openid',
    'email',
    'https://www.googleapis.com/auth/gmail.readonly',
  ];

  final BookingApi api;
  final HistoryImportWatcher imports;

  /// The app's root navigator: it stays mounted after the login page closes.
  final NavigatorState navigator;
  final ScaffoldMessengerState messenger;

  Future<void> offer(GoogleSignInAccount account) async {
    try {
      if (await _alreadyConnected(account.email)) return;
      if (!navigator.mounted) return;
      final proceed = await showModalBottomSheet<bool>(
        context: navigator.context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => _GmailConnectSheet(email: account.email),
      );
      if (proceed != true) return;

      final authorization = await account.authorizationClient.authorizeServer(
        scopes,
      );
      if (authorization == null) {
        _say(
          'Gmail could not be connected. Try again from Connected Accounts.',
        );
        return;
      }
      await api.object(
        '/connected-accounts/gmail/connect-code',
        method: 'POST',
        data: {'server_auth_code': authorization.serverAuthCode},
      );
      _say('Gmail connected. Adding your bookings from the last 30 days.');
      await imports.check(justQueued: true);
    } on GoogleSignInException catch (error) {
      if (error.code != GoogleSignInExceptionCode.canceled) {
        _say(
          'Gmail could not be connected. Try again from Connected Accounts.',
        );
      }
    } on ApiFailure catch (error) {
      _say(error.message);
    }
  }

  Future<bool> _alreadyConnected(String email) async {
    final accounts = await api.list('/connected-accounts');
    return accounts.any(
      (account) =>
          account['provider'] == 'gmail' &&
          account['status'] != 'disconnected' &&
          (account['email'] as String?)?.toLowerCase() == email.toLowerCase(),
    );
  }

  void _say(String message) {
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _GmailConnectSheet extends StatelessWidget {
  const _GmailConnectSheet({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: HubSvgIcon(
                'accounts/gmail',
                color: AppColors.gmailRed,
                size: 44,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Find your bookings automatically',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Let ${AppConfig.appName} read booking emails in $email. '
              'We add bookings from the last 30 days now, and new ones as '
              'they arrive.',
              textAlign: TextAlign.center,
              style: muted,
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'We only read booking emails and keep just the ticket '
                    'details. Disconnect any time.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            if (AppConfig.googleReviewPending) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 20,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${AppConfig.appName} is still completing Google\u2019s '
                      'review, so Google may show a safety notice first. It '
                      'is safe to continue.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            HubPrimaryButton(
              onPressed: () => Navigator.pop(context, true),
              trailingArrow: false,
              child: const Text('Connect Gmail'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}
