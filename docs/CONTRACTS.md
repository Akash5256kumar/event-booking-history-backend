# Platform Contracts (frozen — additive changes only)

This file is the single source of truth shared by the Laravel backend and the Flutter app.
Fields may be **added** (optional / nullable); never renamed or removed without updating both sides.

## 1. Conventions

- Base path: `/api/v1`. JSON everywhere, **snake_case** keys.
- Auth: `Authorization: Bearer <sanctum token>`. Unauthenticated → `401`.
- Timestamps: ISO-8601 with offset, UTC from the server (`2026-12-20T04:30:00+00:00`). Each booking/event also carries its own IANA `timezone` for display.
- Money: `price` is a **string decimal** (`"5500.00"`) + `currency` (ISO-4217). `null` when unknown — never invented.
- IDs: integers.
- Idempotency: creating POSTs accept an optional `Idempotency-Key` header (uuid).
- Request id: server echoes/creates `X-Request-Id`.

### 1.1 Envelope

Success:
```json
{ "success": true, "message": "Bookings retrieved successfully", "data": {}, "meta": {} }
```
Paginated lists: `data` is an array and
```json
"meta": { "current_page": 1, "last_page": 3, "per_page": 20, "total": 51 }
```
Error:
```json
{ "success": false, "message": "The given data was invalid.", "error": { "code": "VALIDATION_ERROR", "details": { "email": ["The email has already been taken."] } } }
```

### 1.2 HTTP status + error codes

| HTTP | `error.code` | When |
|---|---|---|
| 401 | `UNAUTHENTICATED` | missing/expired token |
| 401 | `INVALID_CREDENTIALS` | login failed |
| 403 | `FORBIDDEN` | policy denied / not admin |
| 403 | `EMAIL_NOT_VERIFIED` | route requires verified email |
| 404 | `NOT_FOUND` | missing **or not owned** (never leak existence) |
| 409 | `CONFLICT` | e.g. account already connected to another user |
| 410 | `CODE_EXPIRED` | OTP expired |
| 422 | `VALIDATION_ERROR` | form validation (`details` = field → messages) |
| 422 | `INVALID_CODE` | wrong OTP |
| 422 | `INTEGRATION_NOT_CONFIGURED` | provider credentials missing on server |
| 422 | `UNSUPPORTED_FILE` | upload type/size rejected |
| 429 | `RATE_LIMITED` | throttled (`Retry-After` header) |
| 502 | `UPSTREAM_ERROR` | provider (Google/Microsoft/AI) failure |
| 500 | `SERVER_ERROR` | never includes exception text |

## 2. Enums (string values)

- `usage_type`: `personal | professional | both`
- `booking.category`: `travel | accommodation | entertainment | sports | professional | other`
- `booking.subcategory`: `flight | train | bus | cab | car_rental | hotel | resort | hostel | vacation_rental | movie | concert | theatre | comedy | cricket | football | other_sports | conference | workshop | seminar | exhibition | corporate_event | restaurant | appointment | educational_event | other`
- `booking.booking_status`: `detected | pending_verification | confirmed | active | completed | cancelled | modified | refunded | partially_refunded | failed | unknown`
- `booking.payment_status`: `paid | pending | refunded | partially_refunded | failed | unknown`
- `booking.timeline` (server-computed): `upcoming | live | past | cancelled | unscheduled`
- `connected_account.provider`: `gmail | outlook`
- `connected_account.status`: `active | paused | reauth_required | error | disconnected`
- `sync_status`: `running | success | failed`
- `source_type`: `gmail | outlook | document | manual`
- `document.processing_status`: `uploaded | processing | processed | needs_review | failed`
- `document.document_type`: `ticket | itinerary | hotel_voucher | invoice | screenshot | other`
- `event.event_status`: `scheduled | postponed | rescheduled | cancelled | completed`
- `event.source.provider`: `ticketmaster | predicthq | manual`
- `notification.type`: `booking_detected | booking_modified | booking_cancelled | booking_reminder | event_reminder | event_recommended | sync_failed | account_reauth_required`
- `reminder.remindable_type`: `booking | event`; `reminder.status`: `scheduled | sent | cancelled | failed`
- `calendar_item.kind`: `booking | event | calendar_entry`

## 3. Resources

### User (`GET /auth/me`, `GET /profile`)
```json
{
  "id": 1, "name": "Asha Rao", "email": "asha@example.com",
  "email_verified": true, "email_verified_at": "…", "role": "user",
  "onboarding_completed": false,
  "profile": { "phone": null, "city": "Bengaluru", "state": "Karnataka", "country": "IN",
               "timezone": "Asia/Kolkata", "usage_type": "both", "organization": null,
               "job_title": null, "avatar_url": null },
  "created_at": "…"
}
```

### Preferences (`GET/PUT /preferences`)
```json
{
  "usage_type": "both",
  "interests": ["music", "technology"],
  "event_country": "IN", "event_city": "Mumbai",
  "notifications": { "booking_detected": true, "booking_modified": true, "booking_cancelled": true,
                     "booking_reminder": true, "event_reminder": true, "event_recommended": true,
                     "sync_failed": true, "account_reauth_required": true },
  "default_reminder_offsets": [1440, 720, 180, 60],
  "category_reminder_offsets": { "travel": [1440, 180] },
  "calendar_sync_enabled": false,
  "onboarding_completed": true
}
```
`PUT` accepts any subset of these keys. Offsets are minutes before start.

### ConnectedAccount
```json
{
  "id": 7, "provider": "gmail", "email": "asha@gmail.com", "display_name": "Asha Rao",
  "status": "active", "sync_enabled": true,
  "connected_at": "…", "cursor_established_at": "…",
  "last_synced_at": "…", "last_sync_status": "success", "last_sync_message": null,
  "is_sandbox": false
}
```

### Booking (list item)
```json
{
  "id": 42, "title": "Delhi → Mumbai Flight", "category": "travel", "subcategory": "flight",
  "provider": "Example Airlines", "booking_reference": "ABC123",
  "booking_date": "2026-12-14",
  "start_datetime": "2026-12-20T04:30:00+00:00", "end_datetime": "2026-12-20T06:45:00+00:00",
  "timezone": "Asia/Kolkata",
  "location": "Delhi", "destination": "Mumbai", "venue": null, "address": null,
  "price": "5500.00", "currency": "INR",
  "payment_status": "paid", "booking_status": "confirmed", "timeline": "upcoming",
  "needs_verification": false, "confidence_score": 0.97,
  "ticket_url": null, "provider_url": null,
  "documents_count": 1, "sources_count": 2,
  "linked_event_id": null,
  "created_at": "…", "updated_at": "…"
}
```

### BookingDetail (`GET /bookings/{id}`) = Booking + 
```json
{
  "metadata": { "passengers": ["Asha Rao"], "seat": "12A", "pnr": "…" },
  "sources": [ { "id": 3, "source_type": "gmail", "account_email": "asha@gmail.com",
                 "subject": "Your e-ticket", "sender": "no-reply@airline.example",
                 "received_at": "…", "relation": "created" } ],
  "documents": [ Document ],
  "status_history": [ StatusHistoryItem ],
  "reminders": [ Reminder ]
}
```
### StatusHistoryItem
```json
{ "id": 1, "from_status": "confirmed", "to_status": "modified", "reason": "Departure time changed",
  "changed_by": "system", "changes": { "start_datetime": { "old": "…", "new": "…" } }, "created_at": "…" }
```

### Booking summary (`GET /bookings/summary`)
```json
{ "total": 12, "upcoming": 4, "active": 1, "past": 6, "cancelled": 1, "needs_verification": 1,
  "next_booking": Booking|null,
  "recent_updates": [ { "booking_id": 42, "title": "…", "to_status": "modified", "reason": "…", "changed_at": "…" } ] }
```

### Document
```json
{ "id": 5, "booking_id": 42, "original_name": "eticket.pdf", "mime_type": "application/pdf",
  "size_bytes": 182233, "document_type": "ticket", "processing_status": "processed",
  "processing_error": null, "download_url": "https://…signed…", "download_url_expires_at": "…",
  "created_at": "…" }
```
`download_url` is a temporary signed URL (≤ 10 min). Upload: `multipart/form-data` with `file` (pdf, jpg, jpeg, png, webp, heic; ≤ 10 MB), optional `booking_id`, optional `document_type`.

### Event
```json
{
  "id": 9, "title": "Sunburn Arena", "description": "…",
  "category": { "slug": "music", "name": "Music" },
  "organizer": "…", "start_datetime": "…", "end_datetime": null, "timezone": "Asia/Kolkata",
  "venue": "…", "address": "…", "city": "Mumbai", "state": "Maharashtra", "country": "IN",
  "latitude": 19.07, "longitude": 72.87, "image_url": "https://…",
  "ticket_price": "999.00", "ticket_price_max": "4999.00", "currency": "INR",
  "registration_url": "https://…", "event_status": "scheduled",
  "source": { "provider": "ticketmaster", "source_url": "https://…" },
  "first_discovered_at": "…", "last_verified_at": "…",
  "is_booked": false, "user_booking": null
}
```
`user_booking` (only when the **current user** has a matching booking): `{ "booking_id": 42, "booking_status": "confirmed", "match_type": "exact" }`. Never stored on the event row.

### EventCategory
`{ "id": 1, "slug": "music", "name": "Music", "icon": "music" }`
Slugs: `concerts, music, sports, business, technology, education, conferences, workshops, exhibitions, entertainment, lifestyle, food`.

### Notification
```json
{ "id": 11, "type": "booking_detected", "title": "New booking detected", "body": "…",
  "data": { "route": "/bookings/42", "booking_id": 42 }, "read_at": null, "created_at": "…" }
```
FCM push `data` payload carries the same `type`, `route`, and ids as strings.
Deep-link routes: `/bookings/{id}`, `/events/{id}`, `/accounts`, `/accounts/{id}`, `/notifications`.

### Reminder
```json
{ "id": 3, "remindable_type": "booking", "remindable_id": 42, "offset_minutes": 180,
  "remind_at": "…", "status": "scheduled", "source": "default" }
```

### CalendarItem (`GET /calendar?from=YYYY-MM-DD&to=YYYY-MM-DD`)
```json
{ "kind": "booking", "id": 42, "title": "…", "start": "…", "end": "…", "all_day": false,
  "category": "travel", "status": "confirmed", "timeline": "upcoming", "location": "Delhi" }
```

### ConnectedCalendar
`{ "id": 2, "provider": "google_calendar", "name": "Personal", "email": "…", "sync_enabled": true, "last_synced_at": "…" }`

## 4. Endpoints

### Auth (`/auth`) — throttled
| Method | Path | Body | Data |
|---|---|---|---|
| POST | `/auth/register` | name, email, password, password_confirmation, device_name | `{ token, user }` (201) — also sends email OTP |
| POST | `/auth/login` | email, password, device_name | `{ token, user }` |
| POST | `/auth/social/google` | id_token, device_name | `{ token, user, is_new_user }` |
| POST | `/auth/social/apple` | identity_token, name?, device_name | `{ token, user, is_new_user }` |
| POST | `/auth/logout` | – | null (revokes current token) |
| POST | `/auth/logout-all` | – | null |
| GET | `/auth/me` | – | User |
| POST | `/auth/email/send-code` | – | null |
| POST | `/auth/email/verify` | code | User |
| POST | `/auth/forgot-password` | email | null (always 200 — no account enumeration) |
| POST | `/auth/reset-password` | email, code, password, password_confirmation | null |

### Profile & preferences
| GET | `/profile` | | User |
| PUT | `/profile` | name, phone, city, state, country, timezone, usage_type, organization, job_title | User |
| DELETE | `/profile` | password (if user has one), confirm=`DELETE` | null — deletes account + all imported data, revokes provider tokens |
| GET | `/profile/export` | | JSON export of the user's data |
| GET/PUT | `/preferences` | see Preferences | Preferences |
| POST | `/devices` | fcm_token, platform (`android|ios`), device_name, app_version | null |
| DELETE | `/devices` | fcm_token | null |

### Connected accounts
| GET | `/connected-accounts` | | ConnectedAccount[] |
| POST | `/connected-accounts/gmail/connect` | – | `{ authorization_url, state, expires_at }` |
| POST | `/connected-accounts/outlook/connect` | – | same |
| GET | `/oauth/google/callback`, `/oauth/microsoft/callback` | (browser) | 302 → `{scheme}://oauth-complete?status=success|error&provider=…&account_id=…&error=…` |
| GET | `/connected-accounts/{id}` | | ConnectedAccount + `recent_syncs: SyncLog[]` |
| POST | `/connected-accounts/{id}/sync` | | `{ queued: true }` (202) |
| POST | `/connected-accounts/{id}/pause` | | ConnectedAccount |
| POST | `/connected-accounts/{id}/resume` | | ConnectedAccount |
| POST | `/connected-accounts/{id}/reconnect` | | `{ authorization_url, state, expires_at }` |
| DELETE | `/connected-accounts/{id}` | `delete_data` (bool, default false) | null |

SyncLog: `{ id, trigger, status, started_at, finished_at, messages_seen, messages_processed, bookings_created, bookings_updated, error_message }`

### Bookings (all owner-scoped)
| GET | `/bookings` | query: `timeline`, `category`, `subcategory`, `provider`, `status`, `from`, `to`, `q`, `sort` (`start_asc|start_desc|created_desc`), `page`, `per_page` (≤50) | Booking[] paginated |
| GET | `/bookings/summary` | | Summary |
| GET | `/bookings/upcoming` · `/bookings/active` · `/bookings/past` | same filters | Booking[] paginated |
| GET | `/bookings/search` | `q` (+ filters) | Booking[] paginated |
| GET | `/bookings/providers` | | `string[]` distinct providers (for filter UI) |
| GET | `/bookings/{id}` | | BookingDetail |
| GET | `/bookings/{id}/documents` | | Document[] |
| GET | `/bookings/{id}/history` | | StatusHistoryItem[] |
| POST | `/bookings/{id}/confirm` | | BookingDetail — user verifies a `pending_verification` booking |
| POST | `/bookings/{id}/dismiss` | | null — user rejects a false detection (soft-deleted, audit kept) |

### Events
| GET | `/events` | `country`, `state`, `city`, `category` (slug), `from`, `to`, `q`, `min_price`, `max_price`, `source`, `interests_only` (bool), `page`, `per_page` | Event[] paginated |
| GET | `/events/trending` · `/events/upcoming` · `/events/recommended` · `/events/new` · `/events/professional` | `city`, `country`, `per_page` | Event[] paginated |
| GET | `/events/categories` | | EventCategory[] |
| GET | `/events/cities` | `country` | `[{ city, state, country, events_count }]` |
| GET | `/events/search` | `q` + filters | Event[] paginated |
| GET | `/events/{id}` | | Event |

### Documents
| POST | `/documents/upload` | multipart | Document (201), extraction queued |
| GET | `/documents` | `booking_id?`, `page` | Document[] paginated |
| GET | `/documents/{id}` | | Document |
| DELETE | `/documents/{id}` | | null |

### Notifications & reminders
| GET | `/notifications` | `unread_only`, `page` | Notification[] paginated; `meta.unread_count` |
| PUT | `/notifications/{id}/read` | | Notification |
| POST | `/notifications/read-all` | | null |
| GET | `/reminders` | `remindable_type?`, `remindable_id?` | Reminder[] |
| POST | `/reminders` | remindable_type, remindable_id, offset_minutes | Reminder (201) |
| PUT | `/reminders/{id}` | offset_minutes | Reminder |
| DELETE | `/reminders/{id}` | | null |

### Calendar
| GET | `/calendar` | from, to (≤ 92 days) | CalendarItem[] |
| GET | `/calendars` | | ConnectedCalendar[] |
| POST | `/calendars/google/connect` | | `{ authorization_url, state, expires_at }` |
| POST | `/calendars/{id}/sync` | | `{ queued: true }` |
| DELETE | `/calendars/{id}` | | null |

### Webhooks (no Sanctum; provider-verified, idempotent)
| POST | `/webhooks/gmail` | Pub/Sub push (OIDC bearer verified) | 204 |
| POST | `/webhooks/outlook` | Graph notifications; `?validationToken=` echo as text/plain | 202 |
| POST | `/webhooks/outlook/lifecycle` | Graph lifecycle notifications | 202 |

### Admin (`/admin`, role `admin`, every call audit-logged; no access to email bodies/documents)
`GET /admin/users`, `GET /admin/connected-accounts`, `GET /admin/sync-logs`, `GET /admin/failed-jobs`, `POST /admin/failed-jobs/{uuid}/retry`, `GET /admin/extraction-failures`, `GET /admin/event-providers`, `POST /admin/event-providers/{key}/sync`, `GET|POST|PUT|DELETE /admin/event-categories`, `GET|POST|PUT|DELETE /admin/events`, `POST /admin/events/import` (CSV), `GET|PUT /admin/settings`, `GET /admin/audit-logs`.

## 5. Internal backend contracts

- `App\Contracts\EmailProviderInterface` — Gmail/Outlook adapters (see backend/app/Contracts).
- `App\Contracts\BookingExtractionInterface` — `classify / extract / validate`.
- `App\Contracts\EventProviderInterface` — `fetchEvents / fetchEvent / normalize`.
- `App\Data\NormalizedMessage` — provider-neutral message DTO fed to the pipeline.
- Pipeline entrypoint: `App\Jobs\Processing\ProcessSourceRecord::dispatch($sourceRecordId)`.
- Booking writes only through `App\Services\Bookings\BookingUpsertService`.
- Notifications only through `App\Services\Notifications\NotificationService::send(User, type, title, body, data, dedupeKey)`.
