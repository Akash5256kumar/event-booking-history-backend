// Shared wire enums from CONTRACTS §2. Pure Dart (domain-safe).
//
// Every enum exposes its exact wire value ([wire]) and a tolerant parser
// (`fromWire`) so an unknown future server value never crashes the app.
// Fields may be ADDED here (additive contract); never rename wire values.

/// Who the user is using the app for. Wire: `usage_type`.
enum UsageType {
  personal('personal'),
  professional('professional'),
  both('both');

  const UsageType(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static UsageType? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Top-level booking category. Wire: `booking.category`.
enum BookingCategory {
  travel('travel'),
  accommodation('accommodation'),
  entertainment('entertainment'),
  sports('sports'),
  professional('professional'),
  subscription('subscription'),
  other('other');

  const BookingCategory(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [other].
  static BookingCategory fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => other);
}

/// Fine-grained booking type. Wire: `booking.subcategory`.
enum BookingSubcategory {
  flight('flight'),
  train('train'),
  bus('bus'),
  cab('cab'),
  carRental('car_rental'),
  hotel('hotel'),
  resort('resort'),
  hostel('hostel'),
  vacationRental('vacation_rental'),
  movie('movie'),
  concert('concert'),
  theatre('theatre'),
  comedy('comedy'),
  cricket('cricket'),
  football('football'),
  otherSports('other_sports'),
  conference('conference'),
  workshop('workshop'),
  seminar('seminar'),
  exhibition('exhibition'),
  corporateEvent('corporate_event'),
  restaurant('restaurant'),
  appointment('appointment'),
  educationalEvent('educational_event'),
  streaming('streaming'),
  software('software'),
  membership('membership'),
  otherSubscription('other_subscription'),
  other('other');

  const BookingSubcategory(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [other].
  static BookingSubcategory fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => other);
}

/// Lifecycle status of a booking. Wire: `booking.booking_status`.
enum BookingStatus {
  detected('detected'),
  pendingVerification('pending_verification'),
  confirmed('confirmed'),
  active('active'),
  completed('completed'),
  cancelled('cancelled'),
  modified('modified'),
  refunded('refunded'),
  partiallyRefunded('partially_refunded'),
  failed('failed'),
  unknown('unknown');

  const BookingStatus(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [unknown].
  static BookingStatus fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

/// Payment status of a booking. Wire: `booking.payment_status`.
enum PaymentStatus {
  paid('paid'),
  pending('pending'),
  refunded('refunded'),
  partiallyRefunded('partially_refunded'),
  failed('failed'),
  unknown('unknown');

  const PaymentStatus(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [unknown].
  static PaymentStatus fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unknown);
}

/// Server-computed timeline bucket (Spec §14). Wire: `booking.timeline`.
enum BookingTimeline {
  upcoming('upcoming'),
  live('live'),
  past('past'),
  cancelled('cancelled'),
  unscheduled('unscheduled');

  const BookingTimeline(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [unscheduled].
  static BookingTimeline fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => unscheduled);
}

/// Email provider of a connected account. Wire: `connected_account.provider`.
enum AccountProvider {
  gmail('gmail'),
  outlook('outlook'),
  zoho('zoho');

  const AccountProvider(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static AccountProvider? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Health of a connected email account. Wire: `connected_account.status`.
enum AccountStatus {
  active('active'),
  paused('paused'),
  reauthRequired('reauth_required'),
  error('error'),
  disconnected('disconnected');

  const AccountStatus(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [error].
  static AccountStatus fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => error);
}

/// Result of the last sync run. Wire: `sync_status`.
enum SyncStatus {
  running('running'),
  success('success'),
  failed('failed');

  const SyncStatus(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static SyncStatus? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Where a booking was detected. Wire: `source_type`.
enum SourceType {
  gmail('gmail'),
  outlook('outlook'),
  zoho('zoho'),
  document('document'),
  manual('manual');

  const SourceType(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [manual].
  static SourceType fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => manual);
}

/// Extraction pipeline status of an uploaded document. Wire: `document.processing_status`.
enum DocumentProcessingStatus {
  uploaded('uploaded'),
  processing('processing'),
  processed('processed'),
  needsReview('needs_review'),
  failed('failed');

  const DocumentProcessingStatus(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static DocumentProcessingStatus? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Kind of uploaded document. Wire: `document.document_type`.
enum DocumentType {
  ticket('ticket'),
  itinerary('itinerary'),
  hotelVoucher('hotel_voucher'),
  invoice('invoice'),
  screenshot('screenshot'),
  other('other');

  const DocumentType(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [other].
  static DocumentType fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => other);
}

/// Status of a public event. Wire: `event.event_status`.
enum EventStatus {
  scheduled('scheduled'),
  postponed('postponed'),
  rescheduled('rescheduled'),
  cancelled('cancelled'),
  completed('completed');

  const EventStatus(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [scheduled].
  static EventStatus fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => scheduled);
}

/// Connector a public event came from. Wire: `event.source.provider`.
enum EventSourceProvider {
  ticketmaster('ticketmaster'),
  predicthq('predicthq'),
  allevents('allevents'),
  manual('manual');

  const EventSourceProvider(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; unknown or null values map to [manual].
  static EventSourceProvider fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => manual);
}

/// In-app / push notification type. Wire: `notification.type`.
enum NotificationType {
  bookingDetected('booking_detected'),
  bookingModified('booking_modified'),
  bookingCancelled('booking_cancelled'),
  bookingReminder('booking_reminder'),
  eventReminder('event_reminder'),
  eventRecommended('event_recommended'),
  syncFailed('sync_failed'),
  accountReauthRequired('account_reauth_required'),
  historyImportCompleted('history_import_completed');

  const NotificationType(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static NotificationType? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// What a reminder is attached to. Wire: `reminder.remindable_type`.
enum RemindableType {
  booking('booking'),
  event('event');

  const RemindableType(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static RemindableType? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Delivery status of a reminder. Wire: `reminder.status`.
enum ReminderStatus {
  scheduled('scheduled'),
  sent('sent'),
  cancelled('cancelled'),
  failed('failed');

  const ReminderStatus(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static ReminderStatus? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Source of a calendar item — bookings and public events are never mixed. Wire: `calendar_item.kind`.
enum CalendarItemKind {
  booking('booking'),
  event('event'),
  calendarEntry('calendar_entry');

  const CalendarItemKind(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static CalendarItemKind? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Public event category slugs (CONTRACTS §3 EventCategory). Wire: `EventCategory.slug`.
enum EventCategorySlug {
  concerts('concerts'),
  music('music'),
  sports('sports'),
  business('business'),
  technology('technology'),
  education('education'),
  conferences('conferences'),
  workshops('workshops'),
  exhibitions('exhibitions'),
  entertainment('entertainment'),
  lifestyle('lifestyle'),
  food('food');

  const EventCategorySlug(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static EventCategorySlug? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}

/// Onboarding interests (Spec: Onboarding step 4). Wire: `preferences.interests`.
// SPEC OPEN ITEM: CONTRACTS lists no interest slugs; `food_lifestyle` is our
// assumption for "food & lifestyle" — align with the backend validation list.
enum Interest {
  travel('travel'),
  entertainment('entertainment'),
  sports('sports'),
  music('music'),
  business('business'),
  technology('technology'),
  education('education'),
  workshops('workshops'),
  conferences('conferences'),
  foodLifestyle('food_lifestyle');

  const Interest(this.wire);

  /// Exact string used by the API.
  final String wire;

  /// Parses [value]; returns null for unknown or null values.
  static Interest? fromWire(String? value) {
    for (final e in values) {
      if (e.wire == value) return e;
    }
    return null;
  }
}
