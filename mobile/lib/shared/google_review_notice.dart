import 'package:flutter/material.dart';

import '../core/constants/app_config.dart';
import 'hub_button.dart';

/// Explains Google's "unverified app" notice before an OAuth page opens.
///
/// Returns true when the person chooses to continue, or straight away when
/// Google has already verified the app ([AppConfig.googleReviewPending]).
Future<bool> confirmGoogleReviewNotice(BuildContext context) async {
  if (!AppConfig.googleReviewPending) return true;
  final proceed = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => const _GoogleReviewSheet(),
  );
  return proceed ?? false;
}

class _GoogleReviewSheet extends StatelessWidget {
  const _GoogleReviewSheet();

  /// The domain Google names in its notice: the app's home page domain.
  static String get _domain {
    final labels = Uri.parse(AppConfig.apiBaseUrl).host.split('.');
    return labels.length <= 2
        ? labels.join('.')
        : labels.sublist(labels.length - 2).join('.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.verified_user_outlined,
                  color: scheme.primary,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Google will show a safety notice',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '${AppConfig.appName} is still completing Google\u2019s review, '
              'so Google shows a warning first. It is safe to continue.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            _Step(
              number: 1,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'On the warning screen, tap '),
                    TextSpan(
                      text: '\u201cGo to $_domain (unsafe)\u201d',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                    const TextSpan(text: ' in the red box.'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const _Step(
              number: 2,
              child: Text('Tick the access box and tap Continue.'),
            ),
            const SizedBox(height: 12),
            const _Step(
              number: 3,
              child: Text(
                'We only read booking emails and keep just the ticket details.',
              ),
            ),
            const SizedBox(height: 24),
            HubPrimaryButton(
              onPressed: () => Navigator.pop(context, true),
              trailingArrow: false,
              child: const Text('Continue to Google'),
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

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.child});

  final int number;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: scheme.primary,
          child: Text(
            '$number',
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DefaultTextStyle.merge(
            style: theme.textTheme.bodyMedium,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}
