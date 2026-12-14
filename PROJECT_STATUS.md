# Project status

## Implemented

- Laravel v1 endpoints for authentication, profile, preferences, mailbox connections, booking lists and details, private documents, public events, calendar, notifications, reminders and admin.
- Gmail and Outlook adapters, sandbox mailbox ingestion, booking extraction and revision handling, provider-driven event discovery, Google Calendar read-only sync and FCM delivery.
- Flutter navigation and connected screens for authentication, onboarding, dashboard, bookings, connected accounts, event discovery, calendar, notifications, documents, profile and settings.
- Queue jobs, scheduled sync and renewal, reminder delivery, retention cleanup, production environment template, CI workflows and deployment guides.

## Verification

- The sandbox integration test exercises registration, connection, cursor capture, repeated sync, booking extraction and owner-scoped booking access. It checks exclusion of pre-connection messages and forwarded historical bookings.
- Additional backend tests cover email codes and password reset, document scoping and signed URL generation, public event separation, admin audit logging, Outlook webhook validation and mocked Google Calendar sync.
- Laravel PHPUnit passes 7 tests and 77 assertions. Laravel route caching succeeds.
- Flutter analysis reports no issues and both widget tests pass.
- Android debug APK and iOS simulator app build successfully. Android compiles against SDK 37 using Gradle 9.4.1 and AGP 9.2.1. The iOS deployment target is 15.0. Firebase is pinned to the native SDK version compatible with the current Google Sign-In package.
- Flutter reports a Kotlin Gradle Plugin deprecation for the pinned Firebase Core package. The Android debug build succeeds with the current toolchain.

## Pending acceptance

- Validate Gmail OAuth, Pub/Sub and Microsoft Graph with test mailboxes and deployed HTTPS callbacks.
- Verify Anthropic, Ticketmaster, PredictHQ, Apple and Google sign-in, Firebase and APNs, S3, and outbound SMTP in staging. See [provider configuration](docs/integrations.md) for credentials.
- Run the mobile sandbox flow on physical Android and iOS devices, complete signed release builds and verify CI and Docker deployment with the target MySQL and Redis versions.
- Apple EventKit is outside the implemented calendar path. Google Calendar is available with separate authorization.
