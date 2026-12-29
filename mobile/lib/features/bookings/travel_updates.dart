import 'package:flutter/material.dart';

import '../../core/network/booking_api.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/remote_view.dart';

/// Operator updates picked up from email (new time, gate, platform…) and the
/// link to the official live status page. Both come from the API.
const _activeTimelines = {'upcoming', 'live'};

const _placeFields = {
  'venue': 'Venue',
  'location': 'Location',
  'destination': 'Destination',
  'address': 'Address',
};

Color travelUpdateColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppColors.warningDark
    : AppColors.warningLight;

/// The trip has not happened yet, so its live status is still useful.
bool isActiveTrip(Json booking) =>
    _activeTimelines.contains(booking['timeline']);

/// URL of the official live status page while the trip is upcoming or on.
String? liveStatusUrl(Json booking) =>
    isActiveTrip(booking) ? booking['live_status_url'] as String? : null;

Json _map(Object? value) => value is Json ? value : const {};

Json? _activeChange(Json booking) {
  final change = booking['last_change'];
  if (change is! Json || !isActiveTrip(booking)) return null;
  return change;
}

/// Short badge such as "Time changed" or "Gate updated" for a booking card.
String? travelUpdateBadge(Json booking) {
  final change = _activeChange(booking);
  if (change == null) return null;
  final fields = (change['fields'] as List?)?.cast<String>() ?? const [];
  if (fields.contains('start_datetime')) return 'Time changed';
  final newDetails = _map(_map(_map(change['changes'])['details'])['new']);
  if (newDetails.length == 1) return '${newDetails.keys.first} updated';
  if (newDetails.isNotEmpty) return 'Travel update';
  for (final field in _placeFields.keys) {
    if (fields.contains(field)) return '${_placeFields[field]} changed';
  }
  return null;
}

/// "What changed" card on the booking details page.
class TravelUpdateCard extends StatelessWidget {
  const TravelUpdateCard(this.booking, {super.key});
  final Json booking;

  @override
  Widget build(BuildContext context) {
    final change = _activeChange(booking);
    final badge = travelUpdateBadge(booking);
    if (change == null || badge == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final accent = travelUpdateColor(context);
    final changes = _map(change['changes']);
    final rows = <(String, String?, String)>[
      if (changes['start_datetime'] case final Json time)
        ('Time', _date(time['old']), dateLabel(time['new'])),
      for (final MapEntry(:key, :value) in _placeFields.entries)
        if (changes[key] case final Json place when place['new'] != null)
          (value, place['old'] as String?, place['new'] as String),
      if (changes['details'] case final Json details)
        for (final MapEntry(:key, :value) in _map(details['new']).entries)
          (key, _map(details['old'])[key] as String?, '$value'),
    ];
    final summary = change['summary'] as String?;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            accent.withValues(alpha: .1),
            theme.colorScheme.surface,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: .35)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HubSvgIcon('actions/notification', size: 20, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(badge, style: theme.textTheme.titleSmall),
                  ),
                  Text(
                    timeAgo(change['at']),
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
              if (summary != null && summary.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(summary, style: theme.textTheme.bodySmall),
              ],
              for (final (name, before, after) in rows) ...[
                const SizedBox(height: 8),
                Text(name, style: theme.textTheme.labelSmall),
                const SizedBox(height: 2),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    if (before != null)
                      Text(
                        before,
                        style: theme.textTheme.bodySmall?.copyWith(
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    if (before != null)
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: accent,
                      ),
                    Text(
                      after,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String? _date(Object? value) =>
      value == null ? null : dateLabel(value);
}
