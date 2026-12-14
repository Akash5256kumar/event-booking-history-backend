/// Business parameters, limits and defaults. Pending client decisions are
/// parameters with `SPEC OPEN ITEM` notes (guide §9.4).
abstract final class AppParams {
  // Pagination (CONTRACTS §4: per_page ≤ 50).
  static const int defaultPerPage = 20;
  static const int maxPerPage = 50;

  /// Items fetched for dashboard / discover horizontal sections.
  static const int sectionPreviewCount = 10;

  // Auth.
  static const int otpLength = 6;
  static const int minPasswordLength = 8;
  static const int maxNameLength = 120;

  /// `device_name` sent on login/register — server labels the Sanctum token with it.
  static const String deviceNamePrefix = 'booking-hub';

  // Documents (CONTRACTS §3 Document: ≤ 10 MB; pdf, jpg, jpeg, png, webp, heic).
  static const int maxUploadBytes = 10 * 1024 * 1024;
  static const List<String> allowedUploadExtensions = ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'];

  // Reminders (Spec §19 defaults 24h, 12h, 3h, 1h — minutes before start).
  static const List<int> defaultReminderOffsets = [1440, 720, 180, 60];

  /// Offsets a user can pick from when adding a reminder.
  // SPEC OPEN ITEM: exact choice list not specified; superset of the defaults.
  static const List<int> reminderOffsetChoices = [10080, 2880, 1440, 720, 360, 180, 60, 30, 15];

  // Calendar (CONTRACTS §4: from/to ≤ 92 days).
  static const int calendarMaxRangeDays = 92;

  // Search.
  static const int searchMinChars = 2;

  // Locale / region — India first (Spec: confirmed decisions).
  static const String defaultCountry = 'IN';
  static const String defaultCurrency = 'INR';
  static const String defaultTimezone = 'Asia/Kolkata';

  /// Locale used for money grouping (₹1,00,000). Change when going global.
  static const String moneyLocale = 'en_IN';

  /// Major Indian cities shown first in the city picker (Spec: Discover).
  /// The server list (`GET /events/cities`) is authoritative; this only orders it.
  static const List<String> priorityCities = [
    'Mumbai', 'Delhi', 'Bengaluru', 'Hyderabad', 'Chennai',
    'Kolkata', 'Pune', 'Ahmedabad', 'Jaipur', 'Goa',
  ];

  // Onboarding (Spec: 7 steps).
  static const int onboardingSteps = 7;

  // Connected accounts.
  /// Whether "Disconnect" offers deleting imported data (CONTRACTS `delete_data`).
  static const bool offerDeleteDataOnDisconnect = true;

  // Push.
  static const String androidNotificationChannelId = 'booking_hub_default';

  /// Deep-link host used by the backend OAuth callback (CONTRACTS §4).
  static const String oauthCompleteHost = 'oauth-complete';

  /// Account deletion confirmation word (CONTRACTS `DELETE /profile` confirm=`DELETE`).
  static const String deleteAccountConfirmWord = 'DELETE';
}
