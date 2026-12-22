import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/constants/app_assets.dart';
import '../core/constants/app_config.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 38});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    Theme.of(context).brightness == Brightness.dark
        ? AppAssets.logoDark
        : AppAssets.logo,
    height: size,
    fit: BoxFit.contain,
    alignment: Alignment.centerLeft,
    cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
    semanticLabel: AppConfig.appName,
  );
}

class HubSvgIcon extends StatelessWidget {
  const HubSvgIcon(this.asset, {this.color, this.size, super.key});

  final String asset;
  final Color? color;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final tint =
        color ?? iconTheme.color ?? Theme.of(context).colorScheme.onSurface;
    final extent = size ?? iconTheme.size ?? 26;
    return SvgPicture.asset(
      'assets/icons/$asset.svg',
      width: extent,
      height: extent,
      excludeFromSemantics: true,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
    );
  }
}

class HubIcon extends StatelessWidget {
  const HubIcon(this.icon, {this.accent, this.size = 46, super.key})
    : asset = null;

  const HubIcon.asset(this.asset, {this.accent, this.size = 46, super.key})
    : icon = null;

  final IconData? icon;
  final String? asset;
  final Color? accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = accent ?? scheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(color.withValues(alpha: .18), scheme.surface),
            Color.alphaBlend(color.withValues(alpha: .07), scheme.surface),
          ],
        ),
        borderRadius: BorderRadius.circular(size * .31),
      ),
      child: Center(
        child: asset != null
            ? HubSvgIcon(asset!, color: color, size: size * .58)
            : Icon(icon, color: color, size: size * .58),
      ),
    );
  }
}

class HubPill extends StatelessWidget {
  const HubPill(this.label, {this.accent, this.icon, this.asset, super.key});
  final String label;
  final Color? accent;
  final IconData? icon;
  final String? asset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent ?? theme.colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(alpha: .11),
          theme.colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (asset case final String path) ...[
              HubSvgIcon(path, size: 16, color: color),
              const SizedBox(width: 4),
            ] else if (icon != null) ...[
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HubNotice extends StatelessWidget {
  const HubNotice(this.message, {this.error = false, super.key});
  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = error ? scheme.error : scheme.tertiary;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Color.alphaBlend(color.withValues(alpha: .11), scheme.surface),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_outline,
              color: color,
              size: 23,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Large page title + muted subtitle, matching the Connected Accounts header.
class HubHeader extends StatelessWidget {
  const HubHeader(this.title, this.subtitle, {super.key});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.headlineLarge),
        const SizedBox(height: 5),
        Text(subtitle, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
