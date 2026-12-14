# Architecture

## System overview

```mermaid
flowchart LR
  subgraph Mobile["Flutter app (Android / iOS)"]
    UI[Pages & widgets] --> BLoC[BLoCs / Cubits]
    BLoC --> UC[Use cases] --> Repo[Repositories] --> DS[Remote datasources] --> Dio[DioClient]
  end

  Dio -- "HTTPS /api/v1 (Sanctum bearer)" --> API

  subgraph Backend["Laravel 13 API"]
    API[Controllers + Form Requests + Resources] --> SVC[Services]
    SVC --> DB[(MySQL 8)]
    SVC --> Q[[Redis queues]]
    Q --> W[Queue workers]
    S[Scheduler] --> Q
    W --> DB
  end

  Gmail[(Gmail API + Pub/Sub)] -- push --> WH[Webhooks]
  Graph[(Microsoft Graph)] -- change notifications --> WH
  WH --> Q
  W -- "History / delta sync" --> Gmail
  W -- delta sync --> Graph
  W -- extraction --> LLM[(LLM provider: Anthropic Claude)]
  W -- "events" --> TM[(Ticketmaster / PredictHQ)]
  W -- push --> FCM[(Firebase Cloud Messaging)]
  W -- read-only --> GCal[(Google Calendar)]
  SVC -- private objects + signed URLs --> S3[(S3 / private disk)]
  FCM --> Mobile
```

## Two independent systems

| | Booking aggregation | Event discovery |
|---|---|---|
| Source | User's mailboxes (after connection), uploaded documents | Licensed public feeds, admin/organizer/CSV |
| Tables | `source_*`, `extracted_data`, `bookings`, `booking_*` | `events`, `event_sources`, `event_categories` |
| Ownership | Per user (policies + owner scopes) | Global, public |
| Link | `event_bookings` (user + booking + event, `match_type`) — the only bridge. A public event never becomes a booking, and booking state is never written on an event row. |

## Booking pipeline

```mermaid
sequenceDiagram
  participant P as Gmail/Graph
  participant WH as Webhook
  participant SY as SyncConnectedAccount job
  participant EM as ProcessEmailMessage job
  participant PR as ProcessSourceRecord job (queue: ai)
  participant AI as BookingExtractionInterface
  participant UP as BookingUpsertService
  participant L as Listeners (notifications, reminders, event matching)

  P->>WH: change notification (verified, deduped)
  WH->>SY: dispatch (unique per account)
  SY->>P: history.list / delta since stored cursor
  SY->>EM: one job per new message id
  EM->>EM: insert-or-ignore source_message, received_at ≥ cursor_established_at, pre-filter
  EM->>PR: SourceRecord + encrypted RawIngestionRecord
  PR->>AI: classify + extract (untrusted content, JSON schema)
  AI-->>PR: structured result
  PR->>PR: deterministic validation, historical rule, confidence policy
  PR->>UP: upsert (dedupe → create/update/cancel + status history)
  UP-->>L: BookingCreated / Updated / Cancelled (after commit)
```

Key guarantees:
- **No historical import**: the cursor and `cursor_established_at` are stored during the OAuth callback before any change is processed. Messages received before that instant are ignored, and extracted booking dates older than the connection point are rejected (forwarded old bookings).
- **Idempotency**: `webhook_receipts` (provider, receipt key), unique `(connected_account_id, external_message_id)`, `processing_jobs.idempotency_key`, unique `(booking_id, source_record_id)`, unique reminder keys, notification `dedupe_key`.
- **LLM isolation**: the model returns JSON validated against a backend schema; only `BookingUpsertService` writes bookings.
- **Audit**: every booking field/status change → `booking_status_history` with `{field: {old, new}}`.

## Module map (backend)

| Module | Main code | Routes |
|---|---|---|
| Identity & profile | `Services/Auth`, `Services/Privacy` | `routes/api/v1/auth.php` |
| Email integrations | `Integrations/Email`, `Services/Ingestion`, `Jobs/Sync` | `accounts.php`, `webhooks.php` |
| Extraction & bookings | `Services/Extraction`, `Services/Bookings`, `Jobs/Processing` | `bookings.php` |
| Documents | `Services/Documents`, `Jobs/Documents` | `documents.php` |
| Events | `Integrations/Events`, `Services/Events`, `Jobs/Events` | `events.php` |
| Notifications & reminders | `Services/Notifications`, `Services/Reminders`, `Integrations/Push` | `notifications.php` |
| Calendar | `Integrations/Calendar`, `Services/Calendar` | `calendar.php` |
| Admin | `Services/Admin`, `Controllers/Api/V1/Admin` | `admin.php` |

Each module registers bindings, listeners and schedules in its own service provider (`IntegrationServiceProvider`, `BookingServiceProvider`, `DiscoveryServiceProvider`).

## Mobile

Feature-first Clean Architecture (see `mobile/CONTRACTS.md` and the house standard): `presentation (BLoC) → domain (use cases, entities, repository contracts) ← data (models, datasources, repository impls)`. All network access goes through `DioClient` + `ApiEnvelope`; errors become `Failure` values; no API calls or business rules in widgets. Remote datasources are the production implementation; mock datasources exist only for tests and UI development (`--dart-define=USE_MOCK_API=true`).

## Queues

| Queue | Jobs |
|---|---|
| `high` | push delivery, reminder dispatch |
| `default` | account sync, email fetch, calendar sync |
| `ai` | extraction / document processing (rate-limited by provider) |
| `low` | event provider sync, retention purges |

Worker: `php artisan queue:work redis --queue=high,default,ai,low --tries=5 --backoff=10,60,300`. Failed jobs land in `failed_jobs` and are visible/retryable through the admin API.
