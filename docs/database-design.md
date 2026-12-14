# Database design

MySQL 8 (utf8mb4). Migrations: `backend/database/migrations`. All user-owned tables carry `user_id` with `ON DELETE CASCADE`, so account deletion removes every imported record. Tests run on SQLite with the same migrations; CI also runs them on MySQL.

## ERD

```mermaid
erDiagram
  users ||--|| user_profiles : has
  users ||--|| user_preferences : has
  users ||--o{ user_devices : registers
  users ||--o{ connected_accounts : connects
  users ||--o{ bookings : owns
  users ||--o{ booking_documents : uploads
  users ||--o{ notifications : receives
  users ||--o{ user_reminders : sets
  users ||--o{ connected_calendars : links
  users }o--o{ event_categories : "user_event_interests"

  integration_providers ||--o{ connected_accounts : type
  connected_accounts ||--|| integration_credentials : "encrypted tokens"
  connected_accounts ||--o{ integration_subscriptions : "watch / graph subscription"
  connected_accounts ||--o{ integration_sync_cursors : "historyId / deltaLink"
  connected_accounts ||--o{ sync_logs : logs
  connected_accounts ||--o{ source_messages : receives

  source_messages ||--o| source_records : normalised
  booking_documents ||--o| source_records : normalised
  source_records ||--|| raw_ingestion_records : "encrypted, purged"
  source_records ||--o{ extracted_data : "AI output"
  source_records ||--o{ processing_jobs : tracks

  bookings ||--o{ booking_sources : evidence
  source_records ||--o{ booking_sources : "used by"
  bookings ||--o{ booking_documents : attaches
  bookings ||--o{ booking_status_history : audit

  integration_providers ||--o{ events : publishes
  event_categories ||--o{ events : groups
  events ||--o{ event_sources : "seen at"
  events ||--o{ event_bookings : "matched to"
  bookings ||--o{ event_bookings : "matches"

  connected_calendars ||--o{ calendar_events : contains
  notifications ||--o{ notification_logs : delivery
```

## Tables

### User management
| Table | Purpose | Key constraints |
|---|---|---|
| `users` | identity, `role` (user/admin), social ids, onboarding/last-login timestamps | unique email, google_id, apple_id |
| `user_profiles` | phone, city/state/country, timezone (default Asia/Kolkata), usage_type | unique user_id |
| `user_preferences` | notification toggles, reminder offsets (default + per category), event city/country | unique user_id |
| `user_devices` | FCM tokens | unique `token_hash` (sha256) |
| `verification_codes` | hashed 6-digit OTPs (email verification, password reset) | (email, purpose) |
| `personal_access_tokens` | Sanctum tokens | — |

### Integrations
| Table | Purpose | Key constraints |
|---|---|---|
| `integration_providers` | gmail, outlook, google_calendar, ticketmaster, predicthq, manual + real configuration status | unique key |
| `connected_accounts` | one row per connected mailbox/calendar; status, `cursor_established_at`, last sync result | unique (provider, external_account_id, user_id) |
| `integration_credentials` | access/refresh tokens, **encrypted** (APP_KEY) | unique account |
| `integration_subscriptions` | Gmail watch / Graph subscription + encrypted clientState + expiry | (provider, provider_subscription_id) |
| `integration_sync_cursors` | gmail_history_id / graph_delta_link / gcal_sync_token | unique (account, type) |
| `sync_logs` | per run: trigger, status, counts, sanitised error | — |
| `webhook_receipts` | inbound webhook idempotency | unique (provider, receipt_key) |

### Processing
| Table | Purpose | Key constraints |
|---|---|---|
| `source_messages` | email metadata (subject encrypted), status, ignore reason | unique (account, external_message_id) |
| `source_records` | provider-neutral evidence item (email or document) | (user, content_hash) |
| `raw_ingestion_records` | **encrypted** body + attachments meta; `expires_at` → purged after `RAW_CONTENT_RETENTION_DAYS` | unique source_record |
| `extracted_data` | validated AI output, confidence, status, model, token usage | — |
| `processing_jobs` | pipeline idempotency + attempts | unique idempotency_key |

### Bookings
| Table | Purpose | Key constraints |
|---|---|---|
| `bookings` | unified booking (all spec §14 fields + venue, provider_url, needs_verification, metadata, normalised dedupe keys); soft deletes for user dismissals | (user, provider_key, reference_key), (user, status, start) |
| `booking_sources` | every source that confirmed/updated a booking | unique (booking, source_record) |
| `booking_documents` | private files (disk + path + sha256) | (user, sha256) |
| `booking_status_history` | append-only audit of status and field changes | — |

### Events
| Table | Purpose | Key constraints |
|---|---|---|
| `event_categories` | discovery categories (`is_professional`) | unique slug |
| `events` | public events; **no user state** | unique (provider_id, external_event_id), dedupe_hash |
| `event_sources` | every provider listing of the event | unique (provider, external id) |
| `event_bookings` | user booking ↔ public event | unique (event, booking) |
| `user_event_interests` | user ↔ category | unique pair |

### Calendar, notifications, system
| Table | Purpose |
|---|---|
| `connected_calendars`, `calendar_events` | Google Calendar mirror (read-only), separate from bookings |
| `notifications`, `notification_logs` | in-app inbox + FCM delivery log; unique (user, dedupe_key) |
| `user_reminders` | scheduled reminders; unique (user, type, id, offset) |
| `audit_logs` | security/admin/user actions (no content) |
| `app_settings` | admin-editable configuration |
| `jobs`, `failed_jobs`, `cache`, `sessions` | Laravel infrastructure |

## Retention & privacy
- Raw email/document text: encrypted, purged after 30 days (configurable); structured extracted fields remain.
- Email subjects stored encrypted; sync logs never contain content or tokens.
- Account disconnect removes credentials, cursors and subscriptions; optional `delete_data` removes imported records originating only from that account.
- Account deletion: provider tokens revoked, files deleted from storage, rows removed by cascade.
