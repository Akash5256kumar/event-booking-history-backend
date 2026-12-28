// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get accountsDetailTitle => 'Account';

  @override
  String get accountsOauthCompleteTitle => 'Connecting account';

  @override
  String get accountsTitle => 'Connected accounts';

  @override
  String get authForgotPasswordTitle => 'Forgot password';

  @override
  String get authLoginTitle => 'Sign in';

  @override
  String get authRegisterTitle => 'Create account';

  @override
  String get authResetPasswordTitle => 'Reset password';

  @override
  String get authSplashTagline => 'All your bookings. One place.';

  @override
  String get authVerifyEmailTitle => 'Verify your email';

  @override
  String get bookingsDetailTitle => 'Booking details';

  @override
  String get bookingsTitle => 'My bookings';

  @override
  String get calendarConnectionsTitle => 'Connected calendars';

  @override
  String get calendarTitle => 'Calendar';

  @override
  String coreAccountProvider(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'gmail': 'Gmail',
      'outlook': 'Outlook',
      'zoho': 'Zoho Mail',
      'other': 'Email',
    });
    return '$_temp0';
  }

  @override
  String coreAccountStatus(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'active': 'Active',
      'paused': 'Paused',
      'reauth_required': 'Reconnect needed',
      'error': 'Error',
      'disconnected': 'Disconnected',
      'other': 'Unknown',
    });
    return '$_temp0';
  }

  @override
  String get coreApply => 'Apply';

  @override
  String get coreBack => 'Back';

  @override
  String coreBookingCategory(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'travel': 'Travel',
      'accommodation': 'Accommodation',
      'entertainment': 'Entertainment',
      'sports': 'Sports',
      'professional': 'Professional',
      'subscription': 'Subscription',
      'other': 'Other',
    });
    return '$_temp0';
  }

  @override
  String coreBookingStatus(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'detected': 'Detected',
      'pending_verification': 'Needs verification',
      'confirmed': 'Confirmed',
      'active': 'Active',
      'completed': 'Completed',
      'cancelled': 'Cancelled',
      'modified': 'Modified',
      'refunded': 'Refunded',
      'partially_refunded': 'Partially refunded',
      'failed': 'Failed',
      'other': 'Unknown',
    });
    return '$_temp0';
  }

  @override
  String coreBookingSubcategory(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'flight': 'Flight',
      'train': 'Train',
      'bus': 'Bus',
      'cab': 'Cab',
      'car_rental': 'Car rental',
      'hotel': 'Hotel',
      'resort': 'Resort',
      'hostel': 'Hostel',
      'vacation_rental': 'Vacation rental',
      'movie': 'Movie',
      'concert': 'Concert',
      'theatre': 'Theatre',
      'comedy': 'Comedy',
      'cricket': 'Cricket',
      'football': 'Football',
      'other_sports': 'Sports',
      'conference': 'Conference',
      'workshop': 'Workshop',
      'seminar': 'Seminar',
      'exhibition': 'Exhibition',
      'corporate_event': 'Corporate event',
      'restaurant': 'Restaurant',
      'appointment': 'Appointment',
      'educational_event': 'Educational event',
      'streaming': 'Streaming',
      'software': 'Software',
      'membership': 'Membership',
      'other_subscription': 'Subscription',
      'other': 'Other',
    });
    return '$_temp0';
  }

  @override
  String coreBookingTimeline(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'upcoming': 'Upcoming',
      'live': 'Live',
      'past': 'Past',
      'cancelled': 'Cancelled',
      'other': 'Unscheduled',
    });
    return '$_temp0';
  }

  @override
  String coreCalendarItemKind(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'booking': 'Booking',
      'event': 'Public event',
      'calendar_entry': 'Calendar entry',
      'other': 'Item',
    });
    return '$_temp0';
  }

  @override
  String get coreCancel => 'Cancel';

  @override
  String get coreClear => 'Clear';

  @override
  String get coreClose => 'Close';

  @override
  String get coreConfirm => 'Confirm';

  @override
  String get coreConfirmDiscardAction => 'Discard';

  @override
  String get coreConfirmDiscardMessage =>
      'Your progress on this screen will be lost.';

  @override
  String get coreConfirmDiscardTitle => 'Discard changes?';

  @override
  String get coreContinue => 'Continue';

  @override
  String get coreCopied => 'Copied to clipboard';

  @override
  String get coreCopy => 'Copy';

  @override
  String get coreDelete => 'Delete';

  @override
  String coreDocumentStatus(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'uploaded': 'Uploaded',
      'processing': 'Processing',
      'processed': 'Processed',
      'needs_review': 'Needs review',
      'failed': 'Failed',
      'other': 'Unknown',
    });
    return '$_temp0';
  }

  @override
  String coreDocumentType(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'ticket': 'Ticket',
      'itinerary': 'Itinerary',
      'hotel_voucher': 'Hotel voucher',
      'invoice': 'Invoice',
      'screenshot': 'Screenshot',
      'other': 'Other',
    });
    return '$_temp0';
  }

  @override
  String get coreDone => 'Done';

  @override
  String get coreEdit => 'Edit';

  @override
  String get coreErrorCache => 'Couldn\'t read saved data on this device.';

  @override
  String get coreErrorCodeExpired =>
      'This code has expired. Request a new one.';

  @override
  String get coreErrorConflict => 'This conflicts with existing data.';

  @override
  String get coreErrorEmailNotVerified =>
      'Please verify your email address to continue.';

  @override
  String get coreErrorForbidden => 'You don\'t have access to this.';

  @override
  String get coreErrorGeneric => 'Something went wrong. Please try again.';

  @override
  String get coreErrorIntegrationNotConfigured =>
      'This integration is not available yet.';

  @override
  String get coreErrorInvalidCode => 'That code is not correct.';

  @override
  String get coreErrorInvalidCredentials => 'Incorrect email or password.';

  @override
  String get coreErrorNetwork =>
      'No internet connection. Check your connection and try again.';

  @override
  String get coreErrorNotFound =>
      'We couldn\'t find that. It may have been removed.';

  @override
  String get coreErrorRateLimited =>
      'Too many attempts. Please wait a moment and try again.';

  @override
  String get coreErrorServer =>
      'Our server ran into a problem. Please try again shortly.';

  @override
  String get coreErrorTitle => 'Something went wrong';

  @override
  String get coreErrorUnauthorized =>
      'Your session has expired. Please sign in again.';

  @override
  String get coreErrorUnsupportedFile =>
      'This file type or size is not supported.';

  @override
  String get coreErrorUpstream =>
      'A connected service is not responding. Please try again later.';

  @override
  String coreEventCategory(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'concerts': 'Concerts',
      'music': 'Music',
      'sports': 'Sports',
      'business': 'Business',
      'technology': 'Technology',
      'education': 'Education',
      'conferences': 'Conferences',
      'workshops': 'Workshops',
      'exhibitions': 'Exhibitions',
      'entertainment': 'Entertainment',
      'lifestyle': 'Lifestyle',
      'food': 'Food',
      'other': 'Other',
    });
    return '$_temp0';
  }

  @override
  String coreEventSource(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'ticketmaster': 'Ticketmaster',
      'predicthq': 'PredictHQ',
      'allevents': 'AllEvents',
      'other': 'Added by organiser',
    });
    return '$_temp0';
  }

  @override
  String coreEventStatus(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'scheduled': 'Scheduled',
      'postponed': 'Postponed',
      'rescheduled': 'Rescheduled',
      'cancelled': 'Cancelled',
      'completed': 'Completed',
      'other': 'Unknown',
    });
    return '$_temp0';
  }

  @override
  String get coreHidePassword => 'Hide password';

  @override
  String coreInterest(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'travel': 'Travel',
      'entertainment': 'Entertainment',
      'sports': 'Sports',
      'music': 'Music',
      'business': 'Business',
      'technology': 'Technology',
      'education': 'Education',
      'workshops': 'Workshops',
      'conferences': 'Conferences',
      'food_lifestyle': 'Food & lifestyle',
      'other': 'Other',
    });
    return '$_temp0';
  }

  @override
  String get coreLinkOpenFailed => 'Couldn\'t open the link.';

  @override
  String get coreLoading => 'Loading…';

  @override
  String get coreNavBookings => 'Bookings';

  @override
  String get coreNavCalendar => 'Calendar';

  @override
  String get coreNavDiscover => 'Discover';

  @override
  String get coreNavHome => 'Home';

  @override
  String get coreNavProfile => 'Profile';

  @override
  String get coreNext => 'Next';

  @override
  String get coreNotAvailable => 'Not available';

  @override
  String get coreNotificationChannelDescription =>
      'New bookings, changes, reminders and account alerts';

  @override
  String get coreNotificationChannelName => 'Booking updates';

  @override
  String coreNotificationType(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'booking_detected': 'New booking',
      'booking_modified': 'Booking changed',
      'booking_cancelled': 'Booking cancelled',
      'booking_reminder': 'Booking reminder',
      'event_reminder': 'Event reminder',
      'event_recommended': 'Recommended event',
      'sync_failed': 'Sync problem',
      'account_reauth_required': 'Account needs attention',
      'history_import_completed': 'Email history ready',
      'other': 'Notification',
    });
    return '$_temp0';
  }

  @override
  String get coreOfflineTitle => 'You\'re offline';

  @override
  String coreOfflineUpdatedAt(String time) {
    return 'You\'re offline · updated $time';
  }

  @override
  String get coreOk => 'OK';

  @override
  String get coreOpenLink => 'Open link';

  @override
  String corePaymentStatus(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'paid': 'Paid',
      'pending': 'Payment pending',
      'refunded': 'Refunded',
      'partially_refunded': 'Partially refunded',
      'failed': 'Payment failed',
      'other': 'Payment unknown',
    });
    return '$_temp0';
  }

  @override
  String get corePriceNotAvailable => 'Price not available';

  @override
  String get coreRefresh => 'Refresh';

  @override
  String coreReminderOffset(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes before',
      one: '1 minute before',
      zero: 'At start time',
    );
    return '$_temp0';
  }

  @override
  String coreReminderOffsetDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days before',
      one: '1 day before',
    );
    return '$_temp0';
  }

  @override
  String coreReminderOffsetHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours before',
      one: '1 hour before',
    );
    return '$_temp0';
  }

  @override
  String get coreReset => 'Reset';

  @override
  String get coreRetry => 'Try again';

  @override
  String get coreSave => 'Save';

  @override
  String get coreSearchHint => 'Search';

  @override
  String get coreSeeAll => 'See all';

  @override
  String get coreSessionExpired =>
      'Your session has expired. Please sign in again.';

  @override
  String get coreShowPassword => 'Show password';

  @override
  String get coreSkip => 'Skip';

  @override
  String coreSourceType(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'gmail': 'Gmail',
      'outlook': 'Outlook',
      'zoho': 'Zoho Mail',
      'document': 'Uploaded document',
      'other': 'Added manually',
    });
    return '$_temp0';
  }

  @override
  String get coreSplashLoading => 'Getting things ready…';

  @override
  String coreStepOf(int step, int total, String label) {
    return 'Step $step of $total · $label';
  }

  @override
  String get coreStubMessage => 'This screen is being built.';

  @override
  String coreSyncStatus(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'running': 'Syncing',
      'success': 'Synced',
      'failed': 'Sync failed',
      'other': 'Not synced',
    });
    return '$_temp0';
  }

  @override
  String coreUpdatedAt(String time) {
    return 'Updated $time';
  }

  @override
  String coreUsageType(String value) {
    String _temp0 = intl.Intl.selectLogic(value, {
      'personal': 'Personal',
      'professional': 'Professional',
      'both': 'Both',
      'other': 'Not set',
    });
    return '$_temp0';
  }

  @override
  String get coreValidationEmail => 'Enter a valid email address';

  @override
  String coreValidationMaxLength(int max) {
    return 'Use at most $max characters';
  }

  @override
  String coreValidationOtp(int length) {
    return 'Enter the $length-digit code';
  }

  @override
  String coreValidationPasswordLength(int min) {
    return 'Use at least $min characters';
  }

  @override
  String get coreValidationPasswordMismatch => 'Passwords don\'t match';

  @override
  String get coreValidationRequired => 'This field is required';

  @override
  String get dashboardTitle => 'Home';

  @override
  String get discoverCityTitle => 'Choose city';

  @override
  String get discoverEventDetailTitle => 'Event details';

  @override
  String get discoverListTitle => 'Events';

  @override
  String get discoverSearchTitle => 'Search events';

  @override
  String get discoverTitle => 'Discover events';

  @override
  String get documentsDetailTitle => 'Document';

  @override
  String get documentsTitle => 'Documents';

  @override
  String get documentsUploadTitle => 'Upload document';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get onboardingTitle => 'Welcome';

  @override
  String get profileEditTitle => 'Edit profile';

  @override
  String get profileInterestsTitle => 'Interests';

  @override
  String get profileTitle => 'Profile';

  @override
  String get settingsDataTitle => 'Your data';

  @override
  String get settingsDeleteAccountTitle => 'Delete account';

  @override
  String get settingsNotificationsTitle => 'Notification settings';

  @override
  String get settingsPrivacyTitle => 'Privacy';

  @override
  String get settingsTitle => 'Settings';
}
