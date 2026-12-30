import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../core/constants/app_durations.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../shared/history_import_watcher.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../../shared/remote_view.dart';

/// A connected mailbox on Home: address, sync status, last sync time and,
/// while an email history import runs, how many emails have been checked.
/// Tapping it opens Connected Accounts.
class MailboxSyncCard extends StatelessWidget {
  const MailboxSyncCard(this.account, {super.key});

  final Json account;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final status = account['status'];
    final provider = account['provider'];
    final history = account['latest_history_sync'] as Json?;
    final firstSync = HistoryImportWatcher.awaitingFirstSync(account);
    final brand = switch (provider) {
      'gmail' => AppColors.gmailRed,
      'outlook' => AppColors.outlookBlue,
      'zoho' => AppColors.zohoGreen,
      _ => scheme.primary,
    };
    final statusColor = switch (status) {
      'active' => scheme.tertiary,
      'error' || 'reauth_required' => scheme.error,
      _ => scheme.secondary,
    };
    final radius = BorderRadius.circular(AppRadii.sheet);

    return Pressable(
      scale: .98,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(
                brand.withValues(alpha: dark ? .16 : .09),
                scheme.surface,
              ),
              scheme.surface,
            ],
          ),
          border: Border.all(
            color: brand.withValues(alpha: dark ? .28 : .16),
            width: AppSizes.borderWidth,
          ),
          boxShadow: dark
              ? null
              : [
                  BoxShadow(
                    color: brand.withValues(alpha: .12),
                    blurRadius: AppSpacing.x6,
                    offset: const Offset(0, AppSpacing.x2),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: () => context.push('/accounts'),
              child: Stack(
                children: [
                  // Soft brand-coloured glow in the corner.
                  Positioned(
                    top: -AppSpacing.x10,
                    right: -AppSpacing.x8,
                    child: IgnorePointer(
                      child: Container(
                        width: AppSpacing.x16 * 2,
                        height: AppSpacing.x16 * 2,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              brand.withValues(alpha: dark ? .22 : .14),
                              brand.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: AppSpacing.card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _GlowBadge(
                              color: brand,
                              child: HubIcon.asset(switch (provider) {
                                'gmail' => 'accounts/gmail',
                                'outlook' => 'accounts/outlook',
                                'zoho' => 'accounts/zoho',
                                _ => 'accounts/email',
                              }, accent: brand),
                            ),
                            const SizedBox(width: AppSpacing.x3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    account['email'] as String,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.x1),
                                  Row(
                                    children: [
                                      if (firstSync)
                                        SizedBox.square(
                                          dimension: AppSizes.iconXs,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 1.6,
                                            color: brand,
                                          ),
                                        )
                                      else
                                        HubSvgIcon(
                                          'actions/clock',
                                          size: AppSizes.iconXs,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      const SizedBox(width: AppSpacing.x1),
                                      Flexible(
                                        child: Text(
                                          firstSync
                                              ? 'Syncing your inbox…'
                                              : account['last_synced_at'] ==
                                                    null
                                              ? 'Not synced yet'
                                              : 'Last sync ${dateLabel(account['last_synced_at'])}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.x2),
                            _StatusPill(
                              label(status),
                              color: statusColor,
                              live: status == 'active',
                            ),
                          ],
                        ),
                        if (history != null) ...[
                          const SizedBox(height: AppSpacing.x3),
                          _FadeDivider(color: brand),
                          const SizedBox(height: AppSpacing.x3),
                          HistoryImportStatus(history, embedded: true),
                        ],
                      ],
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

/// Wraps the provider logo in a soft coloured glow.
class _GlowBadge extends StatelessWidget {
  const _GlowBadge({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadii.card),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: .22),
          blurRadius: AppSpacing.x4,
          offset: const Offset(0, AppSpacing.x1),
        ),
      ],
    ),
    child: child,
  );
}

/// Status chip with a glowing dot; the dot is "live" for active mailboxes.
class _StatusPill extends StatelessWidget {
  const _StatusPill(this.text, {required this.color, required this.live});

  final String text;
  final Color color;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(alpha: .12),
          theme.colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(color: color.withValues(alpha: .25)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3 - AppSpacing.x0_5,
          vertical: AppSpacing.x1 + AppSpacing.x0_5,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: AppSizes.markerDot + AppSpacing.x0_5,
              height: AppSizes.markerDot + AppSpacing.x0_5,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: live
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: .6),
                          blurRadius: AppSpacing.x1 + AppSpacing.x0_5,
                          spreadRadius: AppSpacing.x0_5 / 2,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: AppSpacing.x1 + AppSpacing.x0_5),
            Text(
              text,
              style: theme.textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hairline that fades out at both ends.
class _FadeDivider extends StatelessWidget {
  const _FadeDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    height: AppSizes.divider,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          color.withValues(alpha: 0),
          color.withValues(alpha: .25),
          color.withValues(alpha: 0),
        ],
      ),
    ),
  );
}

/// Progress of a mailbox's email history import, updated while it runs.
///
/// [embedded] drops the tinted box when shown inside [MailboxSyncCard],
/// which already provides its own surface.
class HistoryImportStatus extends StatelessWidget {
  const HistoryImportStatus(this.history, {this.embedded = false, super.key});

  final Json history;
  final bool embedded;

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
    final showProgress = processing && seen > 0;
    final progress = seen == 0 ? 0.0 : checked / seen;

    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: AppSizes.avatarSm + AppSpacing.x1,
          height: AppSizes.avatarSm + AppSpacing.x1,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: .22),
                color.withValues(alpha: .08),
              ],
            ),
          ),
          child: Center(
            child: HubSvgIcon(icon, size: AppSizes.iconMd, color: color),
          ),
        ),
        const SizedBox(width: AppSpacing.x3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (showProgress)
                    Text(
                      '${(progress * 100).round()}%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.x0_5),
              Text(message, style: theme.textTheme.bodySmall),
              if (showProgress) ...[
                const SizedBox(height: AppSpacing.x2 + AppSpacing.x0_5),
                _GradientProgress(value: progress, color: color),
              ],
            ],
          ),
        ),
      ],
    );

    if (embedded) return content;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.x3),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: .10), color.withValues(alpha: .04)],
        ),
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: color.withValues(alpha: .18)),
      ),
      child: content,
    );
  }
}

/// Rounded progress bar with a gradient fill that animates to [value].
class _GradientProgress extends StatelessWidget {
  const _GradientProgress({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const height = AppSizes.progressSegmentHeight + AppSpacing.x0_5;
    final radius = BorderRadius.circular(AppRadii.chip);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        borderRadius: radius,
      ),
      alignment: Alignment.centerLeft,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value.clamp(0.0, 1.0)),
        duration: AppDurations.animationSlow,
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => FractionallySizedBox(
          widthFactor: v,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                colors: [color.withValues(alpha: .65), color],
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: .35),
                  blurRadius: AppSpacing.x1 + AppSpacing.x0_5,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
