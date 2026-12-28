import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @accountsDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountsDetailTitle;

  /// No description provided for @accountsOauthCompleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Connecting account'**
  String get accountsOauthCompleteTitle;

  /// No description provided for @accountsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected accounts'**
  String get accountsTitle;

  /// No description provided for @authForgotPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Forgot password'**
  String get authForgotPasswordTitle;

  /// No description provided for @authLoginTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authLoginTitle;

  /// No description provided for @authRegisterTitle.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authRegisterTitle;

  /// No description provided for @authResetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get authResetPasswordTitle;

  /// No description provided for @authSplashTagline.
  ///
  /// In en, this message translates to:
  /// **'All your bookings. One place.'**
  String get authSplashTagline;

  /// No description provided for @authVerifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email'**
  String get authVerifyEmailTitle;

  /// No description provided for @bookingsDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Booking details'**
  String get bookingsDetailTitle;

  /// No description provided for @bookingsTitle.
  ///
  /// In en, this message translates to:
  /// **'My bookings'**
  String get bookingsTitle;

  /// No description provided for @calendarConnectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connected calendars'**
  String get calendarConnectionsTitle;

  /// No description provided for @calendarTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarTitle;

  /// No description provided for @coreAccountProvider.
  ///
  /// In en, this message translates to:
  /// **'{value, select, gmail{Gmail} outlook{Outlook} zoho{Zoho Mail} other{Email}}'**
  String coreAccountProvider(String value);

  /// No description provided for @coreAccountStatus.
  ///
  /// In en, this message translates to:
  /// **'{value, select, active{Active} paused{Paused} reauth_required{Reconnect needed} error{Error} disconnected{Disconnected} other{Unknown}}'**
  String coreAccountStatus(String value);

  /// No description provided for @coreApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get coreApply;

  /// No description provided for @coreBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get coreBack;

  /// No description provided for @coreBookingCategory.
  ///
  /// In en, this message translates to:
  /// **'{value, select, travel{Travel} accommodation{Accommodation} entertainment{Entertainment} sports{Sports} professional{Professional} subscription{Subscription} other{Other}}'**
  String coreBookingCategory(String value);

  /// No description provided for @coreBookingStatus.
  ///
  /// In en, this message translates to:
  /// **'{value, select, detected{Detected} pending_verification{Needs verification} confirmed{Confirmed} active{Active} completed{Completed} cancelled{Cancelled} modified{Modified} refunded{Refunded} partially_refunded{Partially refunded} failed{Failed} other{Unknown}}'**
  String coreBookingStatus(String value);

  /// No description provided for @coreBookingSubcategory.
  ///
  /// In en, this message translates to:
  /// **'{value, select, flight{Flight} train{Train} bus{Bus} cab{Cab} car_rental{Car rental} hotel{Hotel} resort{Resort} hostel{Hostel} vacation_rental{Vacation rental} movie{Movie} concert{Concert} theatre{Theatre} comedy{Comedy} cricket{Cricket} football{Football} other_sports{Sports} conference{Conference} workshop{Workshop} seminar{Seminar} exhibition{Exhibition} corporate_event{Corporate event} restaurant{Restaurant} appointment{Appointment} educational_event{Educational event} streaming{Streaming} software{Software} membership{Membership} other_subscription{Subscription} other{Other}}'**
  String coreBookingSubcategory(String value);

  /// No description provided for @coreBookingTimeline.
  ///
  /// In en, this message translates to:
  /// **'{value, select, upcoming{Upcoming} live{Live} past{Past} cancelled{Cancelled} other{Unscheduled}}'**
  String coreBookingTimeline(String value);

  /// No description provided for @coreCalendarItemKind.
  ///
  /// In en, this message translates to:
  /// **'{value, select, booking{Booking} event{Public event} calendar_entry{Calendar entry} other{Item}}'**
  String coreCalendarItemKind(String value);

  /// No description provided for @coreCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get coreCancel;

  /// No description provided for @coreClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get coreClear;

  /// No description provided for @coreClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get coreClose;

  /// No description provided for @coreConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get coreConfirm;

  /// No description provided for @coreConfirmDiscardAction.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get coreConfirmDiscardAction;

  /// No description provided for @coreConfirmDiscardMessage.
  ///
  /// In en, this message translates to:
  /// **'Your progress on this screen will be lost.'**
  String get coreConfirmDiscardMessage;

  /// No description provided for @coreConfirmDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get coreConfirmDiscardTitle;

  /// No description provided for @coreContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get coreContinue;

  /// No description provided for @coreCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get coreCopied;

  /// No description provided for @coreCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get coreCopy;

  /// No description provided for @coreDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get coreDelete;

  /// No description provided for @coreDocumentStatus.
  ///
  /// In en, this message translates to:
  /// **'{value, select, uploaded{Uploaded} processing{Processing} processed{Processed} needs_review{Needs review} failed{Failed} other{Unknown}}'**
  String coreDocumentStatus(String value);

  /// No description provided for @coreDocumentType.
  ///
  /// In en, this message translates to:
  /// **'{value, select, ticket{Ticket} itinerary{Itinerary} hotel_voucher{Hotel voucher} invoice{Invoice} screenshot{Screenshot} other{Other}}'**
  String coreDocumentType(String value);

  /// No description provided for @coreDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get coreDone;

  /// No description provided for @coreEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get coreEdit;

  /// No description provided for @coreErrorCache.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read saved data on this device.'**
  String get coreErrorCache;

  /// No description provided for @coreErrorCodeExpired.
  ///
  /// In en, this message translates to:
  /// **'This code has expired. Request a new one.'**
  String get coreErrorCodeExpired;

  /// No description provided for @coreErrorConflict.
  ///
  /// In en, this message translates to:
  /// **'This conflicts with existing data.'**
  String get coreErrorConflict;

  /// No description provided for @coreErrorEmailNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Please verify your email address to continue.'**
  String get coreErrorEmailNotVerified;

  /// No description provided for @coreErrorForbidden.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have access to this.'**
  String get coreErrorForbidden;

  /// No description provided for @coreErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get coreErrorGeneric;

  /// No description provided for @coreErrorIntegrationNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'This integration is not available yet.'**
  String get coreErrorIntegrationNotConfigured;

  /// No description provided for @coreErrorInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That code is not correct.'**
  String get coreErrorInvalidCode;

  /// No description provided for @coreErrorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Incorrect email or password.'**
  String get coreErrorInvalidCredentials;

  /// No description provided for @coreErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. Check your connection and try again.'**
  String get coreErrorNetwork;

  /// No description provided for @coreErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t find that. It may have been removed.'**
  String get coreErrorNotFound;

  /// No description provided for @coreErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please wait a moment and try again.'**
  String get coreErrorRateLimited;

  /// No description provided for @coreErrorServer.
  ///
  /// In en, this message translates to:
  /// **'Our server ran into a problem. Please try again shortly.'**
  String get coreErrorServer;

  /// No description provided for @coreErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get coreErrorTitle;

  /// No description provided for @coreErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please sign in again.'**
  String get coreErrorUnauthorized;

  /// No description provided for @coreErrorUnsupportedFile.
  ///
  /// In en, this message translates to:
  /// **'This file type or size is not supported.'**
  String get coreErrorUnsupportedFile;

  /// No description provided for @coreErrorUpstream.
  ///
  /// In en, this message translates to:
  /// **'A connected service is not responding. Please try again later.'**
  String get coreErrorUpstream;

  /// No description provided for @coreEventCategory.
  ///
  /// In en, this message translates to:
  /// **'{value, select, concerts{Concerts} music{Music} sports{Sports} business{Business} technology{Technology} education{Education} conferences{Conferences} workshops{Workshops} exhibitions{Exhibitions} entertainment{Entertainment} lifestyle{Lifestyle} food{Food} other{Other}}'**
  String coreEventCategory(String value);

  /// No description provided for @coreEventSource.
  ///
  /// In en, this message translates to:
  /// **'{value, select, ticketmaster{Ticketmaster} predicthq{PredictHQ} allevents{AllEvents} other{Added by organiser}}'**
  String coreEventSource(String value);

  /// No description provided for @coreEventStatus.
  ///
  /// In en, this message translates to:
  /// **'{value, select, scheduled{Scheduled} postponed{Postponed} rescheduled{Rescheduled} cancelled{Cancelled} completed{Completed} other{Unknown}}'**
  String coreEventStatus(String value);

  /// No description provided for @coreHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get coreHidePassword;

  /// No description provided for @coreInterest.
  ///
  /// In en, this message translates to:
  /// **'{value, select, travel{Travel} entertainment{Entertainment} sports{Sports} music{Music} business{Business} technology{Technology} education{Education} workshops{Workshops} conferences{Conferences} food_lifestyle{Food & lifestyle} other{Other}}'**
  String coreInterest(String value);

  /// No description provided for @coreLinkOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the link.'**
  String get coreLinkOpenFailed;

  /// No description provided for @coreLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get coreLoading;

  /// No description provided for @coreNavBookings.
  ///
  /// In en, this message translates to:
  /// **'Bookings'**
  String get coreNavBookings;

  /// No description provided for @coreNavCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get coreNavCalendar;

  /// No description provided for @coreNavDiscover.
  ///
  /// In en, this message translates to:
  /// **'Discover'**
  String get coreNavDiscover;

  /// No description provided for @coreNavHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get coreNavHome;

  /// No description provided for @coreNavProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get coreNavProfile;

  /// No description provided for @coreNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get coreNext;

  /// No description provided for @coreNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Not available'**
  String get coreNotAvailable;

  /// No description provided for @coreNotificationChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'New bookings, changes, reminders and account alerts'**
  String get coreNotificationChannelDescription;

  /// No description provided for @coreNotificationChannelName.
  ///
  /// In en, this message translates to:
  /// **'Booking updates'**
  String get coreNotificationChannelName;

  /// No description provided for @coreNotificationType.
  ///
  /// In en, this message translates to:
  /// **'{value, select, booking_detected{New booking} booking_modified{Booking changed} booking_cancelled{Booking cancelled} booking_reminder{Booking reminder} event_reminder{Event reminder} event_recommended{Recommended event} sync_failed{Sync problem} account_reauth_required{Account needs attention} history_import_completed{Email history ready} other{Notification}}'**
  String coreNotificationType(String value);

  /// No description provided for @coreOfflineTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline'**
  String get coreOfflineTitle;

  /// No description provided for @coreOfflineUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline · updated {time}'**
  String coreOfflineUpdatedAt(String time);

  /// No description provided for @coreOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get coreOk;

  /// No description provided for @coreOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get coreOpenLink;

  /// No description provided for @corePaymentStatus.
  ///
  /// In en, this message translates to:
  /// **'{value, select, paid{Paid} pending{Payment pending} refunded{Refunded} partially_refunded{Partially refunded} failed{Payment failed} other{Payment unknown}}'**
  String corePaymentStatus(String value);

  /// No description provided for @corePriceNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Price not available'**
  String get corePriceNotAvailable;

  /// No description provided for @coreRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get coreRefresh;

  /// No description provided for @coreReminderOffset.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =0{At start time} =1{1 minute before} other{{minutes} minutes before}}'**
  String coreReminderOffset(int minutes);

  /// No description provided for @coreReminderOffsetDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day before} other{{days} days before}}'**
  String coreReminderOffsetDays(int days);

  /// No description provided for @coreReminderOffsetHours.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{1 hour before} other{{hours} hours before}}'**
  String coreReminderOffsetHours(int hours);

  /// No description provided for @coreReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get coreReset;

  /// No description provided for @coreRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get coreRetry;

  /// No description provided for @coreSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get coreSave;

  /// No description provided for @coreSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get coreSearchHint;

  /// No description provided for @coreSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get coreSeeAll;

  /// No description provided for @coreSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Please sign in again.'**
  String get coreSessionExpired;

  /// No description provided for @coreShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get coreShowPassword;

  /// No description provided for @coreSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get coreSkip;

  /// No description provided for @coreSourceType.
  ///
  /// In en, this message translates to:
  /// **'{value, select, gmail{Gmail} outlook{Outlook} zoho{Zoho Mail} document{Uploaded document} other{Added manually}}'**
  String coreSourceType(String value);

  /// No description provided for @coreSplashLoading.
  ///
  /// In en, this message translates to:
  /// **'Getting things ready…'**
  String get coreSplashLoading;

  /// No description provided for @coreStepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total} · {label}'**
  String coreStepOf(int step, int total, String label);

  /// No description provided for @coreStubMessage.
  ///
  /// In en, this message translates to:
  /// **'This screen is being built.'**
  String get coreStubMessage;

  /// No description provided for @coreSyncStatus.
  ///
  /// In en, this message translates to:
  /// **'{value, select, running{Syncing} success{Synced} failed{Sync failed} other{Not synced}}'**
  String coreSyncStatus(String value);

  /// No description provided for @coreUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String coreUpdatedAt(String time);

  /// No description provided for @coreUsageType.
  ///
  /// In en, this message translates to:
  /// **'{value, select, personal{Personal} professional{Professional} both{Both} other{Not set}}'**
  String coreUsageType(String value);

  /// No description provided for @coreValidationEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get coreValidationEmail;

  /// No description provided for @coreValidationMaxLength.
  ///
  /// In en, this message translates to:
  /// **'Use at most {max} characters'**
  String coreValidationMaxLength(int max);

  /// No description provided for @coreValidationOtp.
  ///
  /// In en, this message translates to:
  /// **'Enter the {length}-digit code'**
  String coreValidationOtp(int length);

  /// No description provided for @coreValidationPasswordLength.
  ///
  /// In en, this message translates to:
  /// **'Use at least {min} characters'**
  String coreValidationPasswordLength(int min);

  /// No description provided for @coreValidationPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords don\'t match'**
  String get coreValidationPasswordMismatch;

  /// No description provided for @coreValidationRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get coreValidationRequired;

  /// No description provided for @dashboardTitle.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get dashboardTitle;

  /// No description provided for @discoverCityTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose city'**
  String get discoverCityTitle;

  /// No description provided for @discoverEventDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Event details'**
  String get discoverEventDetailTitle;

  /// No description provided for @discoverListTitle.
  ///
  /// In en, this message translates to:
  /// **'Events'**
  String get discoverListTitle;

  /// No description provided for @discoverSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search events'**
  String get discoverSearchTitle;

  /// No description provided for @discoverTitle.
  ///
  /// In en, this message translates to:
  /// **'Discover events'**
  String get discoverTitle;

  /// No description provided for @documentsDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get documentsDetailTitle;

  /// No description provided for @documentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Documents'**
  String get documentsTitle;

  /// No description provided for @documentsUploadTitle.
  ///
  /// In en, this message translates to:
  /// **'Upload document'**
  String get documentsUploadTitle;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome'**
  String get onboardingTitle;

  /// No description provided for @profileEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get profileEditTitle;

  /// No description provided for @profileInterestsTitle.
  ///
  /// In en, this message translates to:
  /// **'Interests'**
  String get profileInterestsTitle;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @settingsDataTitle.
  ///
  /// In en, this message translates to:
  /// **'Your data'**
  String get settingsDataTitle;

  /// No description provided for @settingsDeleteAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get settingsDeleteAccountTitle;

  /// No description provided for @settingsNotificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notification settings'**
  String get settingsNotificationsTitle;

  /// No description provided for @settingsPrivacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get settingsPrivacyTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
