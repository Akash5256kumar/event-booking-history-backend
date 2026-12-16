import 'package:flutter/material.dart';

import 'empty_state.dart';
import 'hub_button.dart';
import 'hub_widgets.dart';

/// One line in a [showHubNotice] dialog: an icon and a short sentence.
typedef HubNoticePoint = ({String icon, String text});

/// Standard app popup for "we are working on it" style messages: a glowing
/// icon, a title, a message, optional points and one primary button.
Future<void> showHubNotice(
  BuildContext context, {
  required String icon,
  required String title,
  required String message,
  List<HubNoticePoint> points = const [],
  String buttonLabel = 'Got it',
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black54,
  transitionDuration: const Duration(milliseconds: 260),
  pageBuilder: (dialogContext, _, _) => _HubNotice(
    icon: icon,
    title: title,
    message: message,
    points: points,
    buttonLabel: buttonLabel,
  ),
  transitionBuilder: (_, animation, _, child) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeIn,
    );
    return FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: .9, end: 1.0).animate(curved),
        child: child,
      ),
    );
  },
);

class _HubNotice extends StatelessWidget {
  const _HubNotice({
    required this.icon,
    required this.title,
    required this.message,
    required this.points,
    required this.buttonLabel,
  });

  final String icon;
  final String title;
  final String message;
  final List<HubNoticePoint> points;
  final String buttonLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Material(
            color: scheme.surface,
            elevation: 12,
            shadowColor: Colors.black38,
            borderRadius: BorderRadius.circular(28),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 28, 22, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HubGlowIcon(icon, size: 88),
                  const SizedBox(height: 18),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (points.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: .06),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          for (final point in points)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  HubSvgIcon(
                                    point.icon,
                                    size: 20,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      point.text,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: HubPrimaryButton(
                      trailingArrow: false,
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(buttonLabel),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
