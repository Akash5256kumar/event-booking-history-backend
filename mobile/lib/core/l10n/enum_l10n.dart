import '../entities/wire_enums.dart';
import '../../l10n/gen/app_localizations.dart';

/// Localized labels for every shared wire enum (keys live in `l10n_parts/core.arb`
/// as ICU `select` messages keyed by the wire value).
extension EnumL10n on AppLocalizations {
  String bookingCategoryLabel(BookingCategory v) => coreBookingCategory(v.wire);
  String bookingSubcategoryLabel(BookingSubcategory v) => coreBookingSubcategory(v.wire);
  String bookingStatusLabel(BookingStatus v) => coreBookingStatus(v.wire);
  String paymentStatusLabel(PaymentStatus v) => corePaymentStatus(v.wire);
  String bookingTimelineLabel(BookingTimeline v) => coreBookingTimeline(v.wire);
  String accountProviderLabel(AccountProvider v) => coreAccountProvider(v.wire);
  String accountStatusLabel(AccountStatus v) => coreAccountStatus(v.wire);
  String syncStatusLabel(SyncStatus v) => coreSyncStatus(v.wire);
  String sourceTypeLabel(SourceType v) => coreSourceType(v.wire);
  String documentStatusLabel(DocumentProcessingStatus v) => coreDocumentStatus(v.wire);
  String documentTypeLabel(DocumentType v) => coreDocumentType(v.wire);
  String eventStatusLabel(EventStatus v) => coreEventStatus(v.wire);
  String eventSourceLabel(EventSourceProvider v) => coreEventSource(v.wire);
  String eventCategoryLabel(EventCategorySlug v) => coreEventCategory(v.wire);
  String interestLabel(Interest v) => coreInterest(v.wire);
  String usageTypeLabel(UsageType v) => coreUsageType(v.wire);
  String notificationTypeLabel(NotificationType v) => coreNotificationType(v.wire);
  String calendarItemKindLabel(CalendarItemKind v) => coreCalendarItemKind(v.wire);

  /// "3 hours before" / "1 day before" for a reminder offset in minutes.
  String reminderOffsetLabel(int minutes) {
    const minutesPerHour = 60;
    const minutesPerDay = 1440;
    if (minutes > 0 && minutes % minutesPerDay == 0) return coreReminderOffsetDays(minutes ~/ minutesPerDay);
    if (minutes > 0 && minutes % minutesPerHour == 0) return coreReminderOffsetHours(minutes ~/ minutesPerHour);
    return coreReminderOffset(minutes);
  }
}
