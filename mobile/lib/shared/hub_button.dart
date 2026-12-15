import 'package:flutter/material.dart';

import 'motion.dart';

/// Primary call to action: an orange gradient pill with a soft glow that
/// shrinks a little while pressed. Fades out when [onPressed] is null.
class HubPrimaryButton extends StatelessWidget {
  const HubPrimaryButton({
    required this.onPressed,
    required this.child,
    this.trailingArrow = true,
    super.key,
  });

  final VoidCallback? onPressed;
  final Widget child;

  /// Shows a → after the label.
  final bool trailingArrow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Pressable(
      child: AnimatedOpacity(
        opacity: enabled ? 1 : .6,
        duration: const Duration(milliseconds: 200),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(scheme.primary, Colors.white, .2)!,
                scheme.primary,
              ],
            ),
            boxShadow: [
              if (enabled)
                BoxShadow(
                  color: scheme.primary.withValues(alpha: .38),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
            ],
          ),
          child: FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              foregroundColor: scheme.onPrimary,
              disabledForegroundColor: scheme.onPrimary,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                child,
                if (trailingArrow) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
