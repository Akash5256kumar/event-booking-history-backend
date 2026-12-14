/// Fixed UTC offsets (minutes) for IANA zones WITHOUT daylight saving time.
///
/// Bookings/events carry their own IANA `timezone` (CONTRACTS §1) and must be
/// displayed in that zone (Spec §14: preserve user timezone). Without a tz
/// database package we can convert exactly only for zones with a fixed offset,
/// which covers India (India-first) and most of Asia / the Gulf.
// SPEC OPEN ITEM: zones with DST (Europe/*, America/*, Australia/Sydney…) fall
// back to device local time. Approve the `timezone` package to make this exact.
abstract final class AppTimezones {
  static const Map<String, int> fixedOffsets = {
    'UTC': 0,
    'Etc/UTC': 0,
    'GMT': 0,
    'Asia/Kolkata': 330,
    'Asia/Calcutta': 330,
    'Asia/Colombo': 330,
    'Asia/Kathmandu': 345,
    'Asia/Dhaka': 360,
    'Asia/Dubai': 240,
    'Asia/Muscat': 240,
    'Asia/Qatar': 180,
    'Asia/Riyadh': 180,
    'Asia/Bahrain': 180,
    'Asia/Kuwait': 180,
    'Asia/Karachi': 300,
    'Asia/Bangkok': 420,
    'Asia/Jakarta': 420,
    'Asia/Ho_Chi_Minh': 420,
    'Asia/Singapore': 480,
    'Asia/Kuala_Lumpur': 480,
    'Asia/Shanghai': 480,
    'Asia/Hong_Kong': 480,
    'Asia/Taipei': 480,
    'Asia/Manila': 480,
    'Australia/Perth': 480,
    'Asia/Tokyo': 540,
    'Asia/Seoul': 540,
    'Africa/Nairobi': 180,
    'Africa/Lagos': 60,
    'Africa/Johannesburg': 120,
  };

  /// Wall-clock time of [instant] in [timezone]. Falls back to device local time
  /// when the zone is unknown or uses DST. The returned value is a *naive*
  /// DateTime (isUtc == false) meant for formatting only.
  static DateTime toZone(DateTime instant, String? timezone) {
    final offset = timezone == null ? null : fixedOffsets[timezone];
    if (offset == null) return instant.toLocal();
    final shifted = instant.toUtc().add(Duration(minutes: offset));
    return DateTime(shifted.year, shifted.month, shifted.day, shifted.hour, shifted.minute, shifted.second);
  }

  /// Whether [timezone] can be converted exactly.
  static bool isExact(String? timezone) => timezone != null && fixedOffsets.containsKey(timezone);
}
