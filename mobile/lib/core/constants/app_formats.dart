import 'package:intl/intl.dart';

import 'app_params.dart';
import 'app_timezones.dart';

/// Every display/wire format in one place. Use these instead of ad-hoc
/// `DateFormat`/`NumberFormat` in features.
abstract final class AppFormats {
  // --- Wire formats (CONTRACTS) ---------------------------------------------

  /// `YYYY-MM-DD` for query params (`from`, `to`).
  static String apiDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

  /// Parses an ISO-8601 timestamp from the API (null-safe, tolerant).
  static DateTime? parseApiDateTime(String? value) =>
      value == null || value.isEmpty ? null : DateTime.tryParse(value);

  /// Parses a CONTRACTS decimal string (`"5500.00"`) — null when unknown.
  static num? parseDecimal(String? value) => value == null ? null : num.tryParse(value);

  // --- Money ------------------------------------------------------------------

  /// `₹5,500` / `₹5,500.50` / `$1,200` — decimals only when non-zero.
  /// [amount] is the CONTRACTS decimal string. Returns null when unknown
  /// (never invent a price — show a "not available" label instead).
  static String? money(String? amount, String? currency) {
    final value = parseDecimal(amount);
    if (value == null) return null;
    final code = (currency == null || currency.isEmpty) ? AppParams.defaultCurrency : currency.toUpperCase();
    final hasFraction = value != value.truncate();
    final symbol = NumberFormat.simpleCurrency(locale: AppParams.moneyLocale, name: code).currencySymbol;
    return NumberFormat.currency(
      locale: AppParams.moneyLocale,
      name: code,
      symbol: symbol,
      decimalDigits: hasFraction ? 2 : 0,
    ).format(value);
  }

  /// Price range for events: `₹999 – ₹4,999`, or a single price.
  static String? moneyRange(String? min, String? max, String? currency) {
    final low = money(min, currency);
    final high = money(max, currency);
    if (low == null) return high;
    if (high == null || high == low) return low;
    return '$low – $high';
  }

  /// Compact count (`1.2K`).
  static String compactCount(num value) => NumberFormat.compact().format(value);

  /// Human file size (`178 KB`, `2.4 MB`).
  static String fileSize(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB'];
    var size = bytes.toDouble();
    var unit = 0;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    final digits = unit == 0 || size >= 10 ? 0 : 1;
    return '${size.toStringAsFixed(digits)} ${units[unit]}';
  }

  // --- Dates & times in the booking/event timezone ---------------------------

  /// Converts an API instant to wall-clock time in the item's IANA [timezone].
  static DateTime inZone(DateTime instant, String? timezone) => AppTimezones.toZone(instant, timezone);

  /// `Sun, 20 Dec 2026` in the item's timezone.
  static String date(DateTime instant, {String? timezone}) =>
      DateFormat('EEE, d MMM yyyy').format(inZone(instant, timezone));

  /// `20 Dec` in the item's timezone.
  static String shortDate(DateTime instant, {String? timezone}) =>
      DateFormat('d MMM').format(inZone(instant, timezone));

  /// `10:00 AM` in the item's timezone.
  static String time(DateTime instant, {String? timezone}) =>
      DateFormat.jm().format(inZone(instant, timezone));

  /// `Sun, 20 Dec · 10:00 AM` in the item's timezone.
  static String dateTime(DateTime instant, {String? timezone}) {
    final local = inZone(instant, timezone);
    return '${DateFormat('EEE, d MMM').format(local)} · ${DateFormat.jm().format(local)}';
  }

  /// `10:00 AM – 12:15 PM` (same day) or full date-times otherwise.
  static String timeRange(DateTime start, DateTime? end, {String? timezone}) {
    if (end == null) return time(start, timezone: timezone);
    final s = inZone(start, timezone);
    final e = inZone(end, timezone);
    final sameDay = s.year == e.year && s.month == e.month && s.day == e.day;
    return sameDay
        ? '${DateFormat.jm().format(s)} – ${DateFormat.jm().format(e)}'
        : '${dateTime(start, timezone: timezone)} – ${dateTime(end, timezone: timezone)}';
  }

  /// `December 2026` — calendar month header.
  static String monthYear(DateTime date) => DateFormat('MMMM yyyy').format(date);

  /// `Mon` — calendar weekday header.
  static String weekdayShort(DateTime date) => DateFormat('EEE').format(date);

  /// `14 Dec, 10:32 AM` in device time — "updated at" / "last synced" labels.
  static String timestamp(DateTime instant) =>
      '${DateFormat('d MMM').format(instant.toLocal())}, ${DateFormat.jm().format(instant.toLocal())}';

  /// Booking reference, upper-cased and trimmed for display.
  static String reference(String value) => value.trim().toUpperCase();

  // --- Input patterns -----------------------------------------------------------

  /// Pragmatic email pattern (server validates authoritatively).
  static final RegExp email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  /// Numeric OTP of [AppParams.otpLength] digits.
  static final RegExp otp = RegExp('^\\d{${AppParams.otpLength}}\$');
}
