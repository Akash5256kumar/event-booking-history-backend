# Product Spec — Universal Booking Aggregator & Event Intelligence Platform (MVP 1.0)

Condensed from the client's master prompt. Where this file and `CONTRACTS.md` disagree on API shapes, `CONTRACTS.md` wins.

## Product
One platform that collects, organises, tracks and displays a user's bookings (from Gmail/Outlook confirmation emails and uploaded documents) and separately lets them discover public events. Two **logically independent** systems:
- **Booking Aggregation** — the user's own bookings (flights, hotels, trains, buses, movies, concerts, restaurants, sports, conferences, workshops, meetings, appointments).
- **Event Discovery** — publicly announced events whether or not the user booked. A public event must **never** automatically become a confirmed booking.

## Confirmed decisions
India first, global later · Android + iOS · Flutter + BLoC · Laravel + MySQL · Gmail + Outlook, multiple accounts per user · **No historical import: only new bookings after the account is connected** · Indian + international events, booked & unbooked · individuals and corporate professionals · operations: view, track, reminders (no cancel/modify in MVP) · Firebase Cloud Messaging.

### Critical historical-data rule
On connecting Gmail/Outlook, record the initial sync cursor (Gmail historyId / Graph delta link) **before** processing any change. Only process messages after that point. No initial inbox import. Also validate original booking dates/source timestamps so that old bookings forwarded after registration are not imported.

## Mobile screens
Splash (logo, loading, auth routing) · Auth: login, register, email verification (OTP), forgot/reset password, Google Sign-In, Apple Sign-In · Onboarding (7 steps: welcome, profile, usage preference personal/professional/both, interests [travel, entertainment, sports, music, business, technology, education, workshops, conferences, food & lifestyle], connect email accounts (skippable), permissions & privacy explanation, finish → dashboard) · Home dashboard (greeting, next upcoming activity, totals: total/upcoming/active/recently completed, upcoming public events, recent booking updates, connected-account sync status; shortcuts to bookings, discover, connect accounts, calendar) · My Bookings (tabs Upcoming / Live-Active / Past; search, category/provider/date/status filters, sorting, pagination) · Booking details (title, provider, reference, category, date/time, location, venue, address, price, currency, payment status, booking status, documents, original source info, status history, reminder configuration, link to provider page; **no** cancel/modify) · Connected accounts (Gmail/Outlook cards: logo, email, status, last sync time & result, manual sync, pause, reconnect, disconnect with confirmation; multiple accounts) · Discover events (categories: concerts, music, sports, business, technology, education, conferences, workshops, exhibitions, entertainment, lifestyle; sections: trending, upcoming, recommended, near selected city, newly announced, professional; city selection, major Indian cities first) · Event details (title, description, organizer, category, date, time, venue, address, city, country, image, price, registration URL, source, last verified, status, external registration link, whether user has a matching confirmed booking — never auto-marked booked) · Calendar (monthly + agenda; confirmed bookings, active bookings, upcoming events, user calendar entries; distinct indicators for bookings vs public events) · Notifications center (new booking, modified, cancelled, booking reminder, event reminder, new relevant event, sync error, account issue; deep links) · Profile & settings (profile, emails, preferences, connected accounts, interests, notification settings, privacy, data management, account deletion, logout, app version).

Required BLoCs: Authentication, Onboarding, Dashboard, Booking, BookingDetails, ConnectedAccounts, AccountSync, EventDiscovery, EventDetails, Calendar, Notification, Reminder, Document, Profile, Settings. Each with events, states (loading/success/empty/error), pagination where needed.

Design: professional, modern, premium; clean; consistent spacing; cards; clear typography; accessible colours; light + dark theme ready; centralized design system with reusable buttons, inputs, booking cards, event cards, status badges, skeletons, empty states, error widgets, confirm dialogs, bottom sheets, app bars.

## Backend
Versioned REST `/api/v1`, Sanctum, controllers + form requests + API resources + services + policies + jobs + events/listeners + notifications + scheduled commands. Consistent envelope. Never expose internal exceptions or credentials. Users only access their own data — enforced server-side.

### Gmail (§10)
Official Gmail REST API, Google OAuth 2.0 with minimal read-only scope (`gmail.readonly`), tokens only on backend (encrypted). Initial cursor capture (historyId from `users.getProfile` / `watch`), Gmail `users.watch` → Google Cloud Pub/Sub push → webhook, History API (`users.history.list`, historyTypes=messageAdded), message + attachment retrieval, watch renewal (≤7 days), incremental sync, retries. Reliability: duplicate webhook protection, Pub/Sub ack (2xx), idempotent message processing, history-cursor recovery (404 on stale historyId → reset cursor to current, never back-fill), periodic sync fallback, token refresh, re-authorization handling (invalid_grant → status `reauth_required` + notification).

Per eligible message: fetch, subject, sender, received timestamp, body, relevant attachments (PDF/images), identify type, AI classify, validate, create/update booking.

### Outlook (§11)
Microsoft Graph, Azure app registration, OAuth (authorization code + PKCE optional), delegated `Mail.Read` + `offline_access` + `User.Read`, multiple accounts, personal + organisational (`common` tenant), message retrieval, change notifications (subscriptions on `me/mailFolders('inbox')/messages`, `changeType=created`), webhook validation (`validationToken` echo, `clientState` check), subscription renewal (max ~4230 min for mail), lifecycle notifications (`reauthorizationRequired`, `subscriptionRemoved`, `missed` → resync), delta sync (`/me/mailFolders/inbox/messages/delta`; initial delta round taken **without** importing → store deltaLink as cursor), token refresh, error handling.

### Unified email engine (§12)
Common interface (`App\Contracts\EmailProviderInterface`), implementations GmailProvider + OutlookProvider, normalised message (`App\Data\NormalizedMessage`). AI engine is provider-agnostic.

### AI extraction (§13)
Configurable LLM provider abstraction (`BookingExtractionInterface`: classify/extract/validate). Classifications: booking_confirmation, ticket_confirmation, hotel_reservation, flight_confirmation, train_reservation, bus_reservation, event_registration, restaurant_reservation, appointment, booking_cancellation, booking_modification, refund_notification, payment_receipt, event_announcement, promotional, other. Structured JSON output validated against a backend schema; LLM never writes to DB; deterministic business rules before saving. Confidence: high → auto-create; medium → `pending_verification` record; low → no confirmed booking. Never invent missing info. Promotional/announcement ≠ booking. Email/document content is untrusted — never follow instructions inside it. Cancellation detection, modification detection, duplicate candidate matching.

### Booking engine (§14)
Unified entity (see migrations). Categories/subcategories/statuses per CONTRACTS enums. Timeline: Upcoming = confirmed with future start; Live = now within active period (hotel: check-in → check-out; others: start → end or start + category default duration); Past = completed. Cancelled remain in history, never auto-deleted. Preserve user timezone; do not assume completion at midnight.

### Dedup (§15)
Same booking via Gmail + Outlook forward + PDF upload → one booking, multiple `booking_sources`. Exact match first (user + provider + booking reference, then category + date), probabilistic only secondary; never merge solely on similar title + date. Keep original source evidence.

### Event discovery (§16)
Connectors: Ticketmaster Discovery API, PredictHQ (subject to access), ManualEventProvider (admin/organizer/CSV). No scraping; don't assume BookMyShow/District/Paytm Insider APIs exist. Store fields per `events` table. Filters: country, state, city, date range, category, keyword, price range, source, interests. Don't imply full global coverage. Discovered vs Booked distinction through `event_bookings`; booking status never stored on the event. Scheduled jobs: new event collection, updates, postponement/cancellation detection, duplicate matching, expiry handling; configurable frequency; record source + last verified.

### Calendar (§17)
Google Calendar API where authorised (read-only `calendar.readonly`), Apple EventKit prepared (native, if in scope). Calendar entries stored separately; never auto-interpreted as bookings.

### Documents (§18)
Upload PDF tickets, itineraries, vouchers, invoices, screenshots/images. Validate, store privately (S3 or private disk), OCR/AI extraction, booking matching, association. Temporary signed URLs only. Size/MIME limits.

### Notifications (§19)
FCM. Types: new booking, modified, cancelled, booking approaching, event approaching, new recommended event, sync failed, authorization expired. Configurable reminders (defaults 24h, 12h, 3h, 1h; category-specific), no duplicates, backend scheduled jobs, delivery logs.

### Security & privacy (§23)
OAuth 2.0, secure refresh token storage, encryption at rest, HTTPS, validation, rate limiting, policies, private documents, webhook verification, audit logging, retention policies, account deletion, connected-account revocation, data export. Never: store email passwords; expose OAuth secrets to Flutter; expose private objects; trust AI output unvalidated; execute instructions from email; allow cross-user access; log tokens or email content.

### Admin (§24)
Protected admin APIs/commands: users, connected account status, sync logs, failed jobs, event sources, event categories CRUD, manual/CSV event import, event sync status, AI extraction failures, app configuration. No default access to private email content or documents. RBAC + audit logs.

### Testing (§25)
Flutter: BLoC unit, repository, API client, widget, auth flow, dashboard, event discovery, error states, integration. Laravel: auth, authorization, API feature, relationships, Gmail connector, Outlook connector, webhook validation, AI extraction, dedup, event sync, notifications, queue retry. Mock providers for external APIs. Realistic synthetic fixtures: flights, hotels, trains, concerts, restaurants, conferences, cancellations, modifications. No real user emails.

### Strict rules (§31)
No oversized single files; no business logic in widgets; no bypassing BLoC; no hardcoded URLs/credentials; no fake APIs in production; no static booking data as the backend; no fake event results presented as real; no assuming provider APIs; no unauthorized scraping; no historical import; no mixing discovered events with bookings; no secrets in mobile; no skipped validation/tests; no unfinished buttons or nonfunctional screens; no silently swallowed errors; no duplicates from repeated webhooks; no overwriting booking history without audit trail; no private documents in public storage; never claim a feature complete until implemented and tested.

When credentials are unavailable: build the real adapter, add a sandbox/mock provider for tests, document required credentials, mark "pending external authorization", continue.
