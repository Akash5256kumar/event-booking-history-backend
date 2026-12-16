import 'package:flutter/material.dart';

import 'hub_widgets.dart';

/// Friendly "nothing here" block: a glowing icon, a title, a short hint and
/// an optional action button.
class HubEmptyState extends StatelessWidget {
  const HubEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 36),
      child: Column(
        children: [
          HubGlowIcon(icon),
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Large icon in a soft gradient circle with a glow, used by empty states and
/// notices.
class HubGlowIcon extends StatelessWidget {
  const HubGlowIcon(this.icon, {this.size = 104, this.accent, super.key});

  final String icon;
  final double size;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = accent ?? scheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(color.withValues(alpha: .2), scheme.surface),
            Color.alphaBlend(color.withValues(alpha: .06), scheme.surface),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: .16),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Center(
        child: HubSvgIcon(icon, size: size * .44, color: color),
      ),
    );
  }
}
