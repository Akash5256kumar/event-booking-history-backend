import 'dart:ui' show Color;

import '../entities/wire_enums.dart';
import 'app_colors.dart';

/// Maps domain statuses to the fixed tone palette so every feature colours
/// the same status the same way.
abstract final class StatusTones {
  /// Tone for a booking status.
  static StatusTone bookingStatus(BookingStatus status) => switch (status) {
    BookingStatus.confirmed || BookingStatus.completed => StatusTone.success,
    BookingStatus.active => StatusTone.info,
    BookingStatus.detected ||
    BookingStatus.pendingVerification => StatusTone.attention,
    BookingStatus.modified ||
    BookingStatus.partiallyRefunded ||
    BookingStatus.refunded => StatusTone.warning,
    BookingStatus.cancelled || BookingStatus.failed => StatusTone.danger,
    BookingStatus.unknown => StatusTone.neutral,
  };

  /// Tone for a payment status.
  static StatusTone paymentStatus(PaymentStatus status) => switch (status) {
    PaymentStatus.paid => StatusTone.success,
    PaymentStatus.pending => StatusTone.attention,
    PaymentStatus.refunded ||
    PaymentStatus.partiallyRefunded => StatusTone.warning,
    PaymentStatus.failed => StatusTone.danger,
    PaymentStatus.unknown => StatusTone.neutral,
  };

  /// Tone for a connected-account status.
  static StatusTone accountStatus(AccountStatus status) => switch (status) {
    AccountStatus.active => StatusTone.success,
    AccountStatus.paused => StatusTone.neutral,
    AccountStatus.reauthRequired => StatusTone.warning,
    AccountStatus.error => StatusTone.danger,
    AccountStatus.disconnected => StatusTone.neutral,
  };

  /// Tone for a sync status.
  static StatusTone syncStatus(SyncStatus status) => switch (status) {
    SyncStatus.running => StatusTone.info,
    SyncStatus.success => StatusTone.success,
    SyncStatus.failed => StatusTone.danger,
  };

  /// Tone for a document processing status.
  static StatusTone documentStatus(DocumentProcessingStatus status) =>
      switch (status) {
        DocumentProcessingStatus.uploaded ||
        DocumentProcessingStatus.processing => StatusTone.info,
        DocumentProcessingStatus.processed => StatusTone.success,
        DocumentProcessingStatus.needsReview => StatusTone.attention,
        DocumentProcessingStatus.failed => StatusTone.danger,
      };

  /// Tone for a public event status.
  static StatusTone eventStatus(EventStatus status) => switch (status) {
    EventStatus.scheduled => StatusTone.info,
    EventStatus.postponed || EventStatus.rescheduled => StatusTone.warning,
    EventStatus.cancelled => StatusTone.danger,
    EventStatus.completed => StatusTone.neutral,
  };

  /// Timeline tone colours from [palette] (Spec §14).
  static ToneColors timeline(AppPalette palette, BookingTimeline timeline) =>
      switch (timeline) {
        BookingTimeline.upcoming => palette.timelineUpcoming,
        BookingTimeline.live => palette.timelineLive,
        BookingTimeline.past => palette.timelinePast,
        BookingTimeline.cancelled => palette.timelineCancelled,
        BookingTimeline.unscheduled => palette.timelineUnscheduled,
      };

  /// Calendar marker colour — bookings vs public events vs calendar entries (Spec §17).
  static Color calendarMarker(AppPalette palette, CalendarItemKind kind) =>
      switch (kind) {
        CalendarItemKind.booking => palette.markerBooking,
        CalendarItemKind.event => palette.markerEvent,
        CalendarItemKind.calendarEntry => palette.markerCalendarEntry,
      };
}
