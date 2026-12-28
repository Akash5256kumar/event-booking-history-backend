import 'package:flutter/material.dart';

import '../entities/wire_enums.dart';

/// Every icon in the app. Features never reference `Icons.*` directly.
abstract final class AppIcons {
  // --- Navigation -------------------------------------------------------------
  static const IconData home = Icons.home_outlined;
  static const IconData homeActive = Icons.home_rounded;
  static const IconData bookings = Icons.confirmation_number_outlined;
  static const IconData bookingsActive = Icons.confirmation_number_rounded;
  static const IconData discover = Icons.explore_outlined;
  static const IconData discoverActive = Icons.explore_rounded;
  static const IconData calendar = Icons.calendar_month_outlined;
  static const IconData calendarActive = Icons.calendar_month_rounded;
  static const IconData profile = Icons.person_outline_rounded;
  static const IconData profileActive = Icons.person_rounded;

  // --- Actions ---------------------------------------------------------------
  static const IconData back = Icons.arrow_back_rounded;
  static const IconData close = Icons.close_rounded;
  static const IconData search = Icons.search_rounded;
  static const IconData clear = Icons.cancel_rounded;
  static const IconData filter = Icons.tune_rounded;
  static const IconData sort = Icons.sort_rounded;
  static const IconData add = Icons.add_rounded;
  static const IconData edit = Icons.edit_outlined;
  static const IconData delete = Icons.delete_outline_rounded;
  static const IconData refresh = Icons.refresh_rounded;
  static const IconData sync = Icons.sync_rounded;
  static const IconData pause = Icons.pause_circle_outline_rounded;
  static const IconData resume = Icons.play_circle_outline_rounded;
  static const IconData reconnect = Icons.link_rounded;
  static const IconData disconnect = Icons.link_off_rounded;
  static const IconData openExternal = Icons.open_in_new_rounded;
  static const IconData copy = Icons.copy_rounded;
  static const IconData share = Icons.ios_share_rounded;
  static const IconData upload = Icons.upload_file_rounded;
  static const IconData download = Icons.download_rounded;
  static const IconData camera = Icons.photo_camera_outlined;
  static const IconData gallery = Icons.photo_library_outlined;
  static const IconData attach = Icons.attach_file_rounded;
  static const IconData more = Icons.more_vert_rounded;
  static const IconData chevronRight = Icons.chevron_right_rounded;
  static const IconData chevronLeft = Icons.chevron_left_rounded;
  static const IconData expand = Icons.expand_more_rounded;
  static const IconData check = Icons.check_rounded;
  static const IconData checkCircle = Icons.check_circle_rounded;
  static const IconData visibility = Icons.visibility_outlined;
  static const IconData visibilityOff = Icons.visibility_off_outlined;
  static const IconData logout = Icons.logout_rounded;
  static const IconData settings = Icons.settings_outlined;
  static const IconData notifications = Icons.notifications_none_rounded;
  static const IconData notificationsActive =
      Icons.notifications_active_outlined;
  static const IconData reminder = Icons.alarm_rounded;
  static const IconData agenda = Icons.view_agenda_outlined;
  static const IconData month = Icons.calendar_view_month_rounded;
  static const IconData today = Icons.today_rounded;

  // --- Fields & info ----------------------------------------------------------
  static const IconData email = Icons.mail_outline_rounded;
  static const IconData password = Icons.lock_outline_rounded;
  static const IconData person = Icons.person_outline_rounded;
  static const IconData phone = Icons.phone_outlined;
  static const IconData organization = Icons.business_rounded;
  static const IconData work = Icons.work_outline_rounded;
  static const IconData location = Icons.place_outlined;
  static const IconData city = Icons.location_city_rounded;
  static const IconData venue = Icons.stadium_outlined;
  static const IconData time = Icons.schedule_rounded;
  static const IconData date = Icons.event_outlined;
  static const IconData price = Icons.payments_outlined;
  static const IconData reference = Icons.tag_rounded;
  static const IconData provider = Icons.storefront_outlined;
  static const IconData document = Icons.description_outlined;
  static const IconData pdf = Icons.picture_as_pdf_outlined;
  static const IconData image = Icons.image_outlined;
  static const IconData history = Icons.history_rounded;
  static const IconData source = Icons.source_outlined;
  static const IconData link = Icons.link_rounded;
  static const IconData timezone = Icons.public_rounded;
  static const IconData language = Icons.language_rounded;
  static const IconData theme = Icons.dark_mode_outlined;
  static const IconData privacy = Icons.privacy_tip_outlined;
  static const IconData shield = Icons.shield_outlined;
  static const IconData data = Icons.storage_rounded;
  static const IconData export = Icons.file_download_outlined;
  static const IconData info = Icons.info_outline_rounded;
  static const IconData help = Icons.help_outline_rounded;
  static const IconData version = Icons.verified_outlined;
  static const IconData interests = Icons.interests_outlined;
  static const IconData star = Icons.star_rounded;
  static const IconData trending = Icons.trending_up_rounded;
  static const IconData newRelease = Icons.fiber_new_rounded;
  static const IconData recommended = Icons.auto_awesome_rounded;
  static const IconData professional = Icons.business_center_outlined;
  static const IconData upcoming = Icons.upcoming_outlined;
  static const IconData live = Icons.sensors_rounded;
  static const IconData past = Icons.history_toggle_off_rounded;
  static const IconData welcome = Icons.waving_hand_outlined;
  static const IconData finish = Icons.celebration_outlined;
  static const IconData usagePersonal = Icons.person_outline_rounded;
  static const IconData usageProfessional = Icons.work_outline_rounded;
  static const IconData usageBoth = Icons.diversity_3_outlined;

  // --- Feedback ---------------------------------------------------------------
  static const IconData error = Icons.error_outline_rounded;
  static const IconData warning = Icons.warning_amber_rounded;
  static const IconData success = Icons.check_circle_outline_rounded;
  static const IconData offline = Icons.cloud_off_rounded;
  static const IconData empty = Icons.inbox_outlined;
  static const IconData verified = Icons.verified_user_outlined;
  static const IconData pending = Icons.hourglass_top_rounded;
  static const IconData lockClock = Icons.lock_clock_outlined;

  // --- Providers / sign-in ------------------------------------------------------
  static const IconData gmail = Icons.mail_rounded;
  static const IconData outlook = Icons.alternate_email_rounded;
  static const IconData zoho = Icons.markunread_mailbox_outlined;
  static const IconData google = Icons.g_mobiledata_rounded;
  static const IconData apple = Icons.apple_rounded;

  /// Badge icon for an email provider.
  static IconData accountProvider(AccountProvider provider) =>
      switch (provider) {
        AccountProvider.gmail => gmail,
        AccountProvider.outlook => outlook,
        AccountProvider.zoho => zoho,
      };

  // --- Domain mappings ------------------------------------------------------------

  /// Booking category icon.
  static IconData bookingCategory(BookingCategory category) =>
      switch (category) {
        BookingCategory.travel => Icons.flight_takeoff_rounded,
        BookingCategory.accommodation => Icons.hotel_rounded,
        BookingCategory.entertainment => Icons.theaters_rounded,
        BookingCategory.sports => Icons.sports_cricket_rounded,
        BookingCategory.professional => Icons.business_center_rounded,
        BookingCategory.subscription => Icons.autorenew_rounded,
        BookingCategory.other => Icons.bookmark_outline_rounded,
      };

  /// Booking subcategory icon.
  static IconData bookingSubcategory(BookingSubcategory sub) => switch (sub) {
    BookingSubcategory.flight => Icons.flight_rounded,
    BookingSubcategory.train => Icons.train_rounded,
    BookingSubcategory.bus => Icons.directions_bus_rounded,
    BookingSubcategory.cab => Icons.local_taxi_rounded,
    BookingSubcategory.carRental => Icons.car_rental_rounded,
    BookingSubcategory.hotel => Icons.hotel_rounded,
    BookingSubcategory.resort => Icons.beach_access_rounded,
    BookingSubcategory.hostel => Icons.bed_rounded,
    BookingSubcategory.vacationRental => Icons.cottage_rounded,
    BookingSubcategory.movie => Icons.movie_rounded,
    BookingSubcategory.concert => Icons.music_note_rounded,
    BookingSubcategory.theatre => Icons.theater_comedy_rounded,
    BookingSubcategory.comedy => Icons.sentiment_very_satisfied_rounded,
    BookingSubcategory.cricket => Icons.sports_cricket_rounded,
    BookingSubcategory.football => Icons.sports_soccer_rounded,
    BookingSubcategory.otherSports => Icons.sports_rounded,
    BookingSubcategory.conference => Icons.groups_rounded,
    BookingSubcategory.workshop => Icons.handyman_rounded,
    BookingSubcategory.seminar => Icons.co_present_rounded,
    BookingSubcategory.exhibition => Icons.museum_rounded,
    BookingSubcategory.corporateEvent => Icons.business_rounded,
    BookingSubcategory.restaurant => Icons.restaurant_rounded,
    BookingSubcategory.appointment => Icons.event_available_rounded,
    BookingSubcategory.educationalEvent => Icons.school_rounded,
    BookingSubcategory.streaming => Icons.live_tv_rounded,
    BookingSubcategory.software => Icons.apps_rounded,
    BookingSubcategory.membership => Icons.card_membership_rounded,
    BookingSubcategory.otherSubscription => Icons.autorenew_rounded,
    BookingSubcategory.other => Icons.bookmark_outline_rounded,
  };

  /// Booking timeline icon.
  static IconData bookingTimeline(BookingTimeline timeline) =>
      switch (timeline) {
        BookingTimeline.upcoming => upcoming,
        BookingTimeline.live => live,
        BookingTimeline.past => past,
        BookingTimeline.cancelled => Icons.cancel_outlined,
        BookingTimeline.unscheduled => Icons.event_busy_outlined,
      };

  /// Booking status icon.
  static IconData bookingStatus(BookingStatus status) => switch (status) {
    BookingStatus.detected => Icons.radar_rounded,
    BookingStatus.pendingVerification => pending,
    BookingStatus.confirmed => Icons.check_circle_outline_rounded,
    BookingStatus.active => live,
    BookingStatus.completed => Icons.task_alt_rounded,
    BookingStatus.cancelled => Icons.cancel_outlined,
    BookingStatus.modified => Icons.edit_calendar_outlined,
    BookingStatus.refunded => Icons.currency_exchange_rounded,
    BookingStatus.partiallyRefunded => Icons.currency_exchange_rounded,
    BookingStatus.failed => error,
    BookingStatus.unknown => help,
  };

  /// Payment status icon.
  static IconData paymentStatus(PaymentStatus status) => switch (status) {
    PaymentStatus.paid => Icons.paid_outlined,
    PaymentStatus.pending => pending,
    PaymentStatus.refunded ||
    PaymentStatus.partiallyRefunded => Icons.currency_exchange_rounded,
    PaymentStatus.failed => error,
    PaymentStatus.unknown => help,
  };

  /// Connected-account status icon.
  static IconData accountStatus(AccountStatus status) => switch (status) {
    AccountStatus.active => Icons.check_circle_outline_rounded,
    AccountStatus.paused => pause,
    AccountStatus.reauthRequired => Icons.key_rounded,
    AccountStatus.error => error,
    AccountStatus.disconnected => disconnect,
  };

  /// Sync status icon.
  static IconData syncStatus(SyncStatus status) => switch (status) {
    SyncStatus.running => sync,
    SyncStatus.success => Icons.cloud_done_outlined,
    SyncStatus.failed => Icons.sync_problem_rounded,
  };

  /// Booking source icon.
  static IconData sourceType(SourceType type) => switch (type) {
    SourceType.gmail => gmail,
    SourceType.outlook => outlook,
    SourceType.zoho => zoho,
    SourceType.document => document,
    SourceType.manual => edit,
  };

  /// Document type icon.
  static IconData documentType(DocumentType type) => switch (type) {
    DocumentType.ticket => Icons.confirmation_number_outlined,
    DocumentType.itinerary => Icons.map_outlined,
    DocumentType.hotelVoucher => Icons.hotel_class_outlined,
    DocumentType.invoice => Icons.receipt_long_outlined,
    DocumentType.screenshot => image,
    DocumentType.other => document,
  };

  /// Document processing status icon.
  static IconData documentStatus(DocumentProcessingStatus status) =>
      switch (status) {
        DocumentProcessingStatus.uploaded => Icons.cloud_upload_outlined,
        DocumentProcessingStatus.processing => Icons.autorenew_rounded,
        DocumentProcessingStatus.processed => Icons.task_alt_rounded,
        DocumentProcessingStatus.needsReview => Icons.rate_review_outlined,
        DocumentProcessingStatus.failed => error,
      };

  /// Event status icon.
  static IconData eventStatus(EventStatus status) => switch (status) {
    EventStatus.scheduled => date,
    EventStatus.postponed => Icons.update_rounded,
    EventStatus.rescheduled => Icons.edit_calendar_outlined,
    EventStatus.cancelled => Icons.event_busy_outlined,
    EventStatus.completed => Icons.task_alt_rounded,
  };

  /// Event source icon.
  static IconData eventSource(EventSourceProvider provider) =>
      switch (provider) {
        EventSourceProvider.ticketmaster => Icons.local_activity_outlined,
        EventSourceProvider.predicthq => Icons.insights_rounded,
        EventSourceProvider.allevents => Icons.event_available_rounded,
        EventSourceProvider.manual => Icons.edit_note_rounded,
      };

  /// Public event category icon (slug from `GET /events/categories`).
  static IconData eventCategory(EventCategorySlug slug) => switch (slug) {
    EventCategorySlug.concerts => Icons.mic_external_on_rounded,
    EventCategorySlug.music => Icons.music_note_rounded,
    EventCategorySlug.sports => Icons.sports_rounded,
    EventCategorySlug.business => Icons.business_center_rounded,
    EventCategorySlug.technology => Icons.memory_rounded,
    EventCategorySlug.education => Icons.school_rounded,
    EventCategorySlug.conferences => Icons.groups_rounded,
    EventCategorySlug.workshops => Icons.handyman_rounded,
    EventCategorySlug.exhibitions => Icons.museum_rounded,
    EventCategorySlug.entertainment => Icons.theaters_rounded,
    EventCategorySlug.lifestyle => Icons.spa_rounded,
    EventCategorySlug.food => Icons.restaurant_rounded,
  };

  /// Event category icon from a raw slug (unknown → generic event icon).
  static IconData eventCategorySlug(String? slug) {
    final parsed = EventCategorySlug.fromWire(slug);
    return parsed == null ? date : eventCategory(parsed);
  }

  /// Onboarding interest icon.
  static IconData interest(Interest interest) => switch (interest) {
    Interest.travel => Icons.flight_takeoff_rounded,
    Interest.entertainment => Icons.theaters_rounded,
    Interest.sports => Icons.sports_rounded,
    Interest.music => Icons.music_note_rounded,
    Interest.business => Icons.business_center_rounded,
    Interest.technology => Icons.memory_rounded,
    Interest.education => Icons.school_rounded,
    Interest.workshops => Icons.handyman_rounded,
    Interest.conferences => Icons.groups_rounded,
    Interest.foodLifestyle => Icons.restaurant_rounded,
  };

  /// Usage type icon.
  static IconData usageType(UsageType type) => switch (type) {
    UsageType.personal => usagePersonal,
    UsageType.professional => usageProfessional,
    UsageType.both => usageBoth,
  };

  /// Notification type icon.
  static IconData notificationType(NotificationType type) => switch (type) {
    NotificationType.bookingDetected => Icons.add_task_rounded,
    NotificationType.bookingModified => Icons.edit_calendar_outlined,
    NotificationType.bookingCancelled => Icons.event_busy_outlined,
    NotificationType.bookingReminder => reminder,
    NotificationType.eventReminder => Icons.alarm_on_rounded,
    NotificationType.eventRecommended => recommended,
    NotificationType.syncFailed => Icons.sync_problem_rounded,
    NotificationType.accountReauthRequired => Icons.key_rounded,
    NotificationType.historyImportCompleted => Icons.mark_email_read_rounded,
  };

  /// Calendar item kind icon.
  static IconData calendarItemKind(CalendarItemKind kind) => switch (kind) {
    CalendarItemKind.booking => bookings,
    CalendarItemKind.event => Icons.local_activity_outlined,
    CalendarItemKind.calendarEntry => calendar,
  };
}
