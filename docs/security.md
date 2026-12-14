# Security & privacy

The platform processes personal email and travel documents. These controls are implemented in code; items marked **(ops)** are deployment responsibilities.

## Authentication & authorization
- Sanctum personal access tokens per device; mobile stores the token in Keychain/Keystore (`flutter_secure_storage`). Logout revokes the current token; "log out everywhere" revokes all.
- Passwords hashed with bcrypt; social sign-in verifies Google ID tokens (audience-checked) and Apple identity tokens (JWKS, issuer, audience).
- OTPs are 6 digits, stored hashed, 10-minute expiry, 5-attempt cap, throttled. Forgot-password responses never reveal whether an account exists.
- Every user-owned query is owner-scoped and guarded by policies; another user's resource returns **404** (existence is not leaked).
- Admin role (RBAC) via `admin` middleware. Admin endpoints never return email subjects/bodies, raw content, tokens or document URLs, and every admin call is audit-logged.

## Third-party credentials
- OAuth client secrets exist only in backend environment variables / secrets manager **(ops)**. The mobile app receives only public config (API base URL, Firebase client config, Google client ids).
- Provider refresh/access tokens are encrypted at rest (Laravel `encrypted` cast, AES-256 with `APP_KEY`), hidden from serialization, never logged.
- Gmail scope is `gmail.readonly`; Outlook uses delegated `Mail.Read` + `offline_access`; Calendar `calendar.readonly`. No email passwords are ever requested or stored.
- Disconnect revokes tokens at the provider (best effort) and deletes credentials, cursors and subscriptions.

## Webhooks
- Gmail: Pub/Sub push with OIDC bearer token verified (signature, audience, optional service-account email); duplicate `messageId`s are ignored.
- Outlook: `validationToken` handshake, per-subscription `clientState` secret compared in constant time; lifecycle notifications handled.
- All webhooks are idempotent (`webhook_receipts`) and rate-limited.

## AI / untrusted content
- Email and document content is treated as untrusted data, delimited in the prompt, and the model is instructed to ignore embedded instructions.
- Output is constrained to a JSON schema and validated deterministically (enums, dates, amounts, https URLs) before any write; the LLM has no tools and cannot write to the database.
- Low-confidence results never create confirmed bookings; medium confidence requires user verification.

## Data protection
- Documents stored on a private disk / private S3 bucket; access only through temporary signed URLs (10 min). **(ops)** S3 bucket must block public access and use SSE (SSE-S3 or SSE-KMS).
- Raw message bodies encrypted and purged after `RAW_CONTENT_RETENTION_DAYS` (default 30); subjects encrypted.
- Database encryption at rest **(ops)**: enable storage encryption on the managed MySQL instance/volume; backups encrypted.
- TLS everywhere **(ops)**: HTTPS only (HSTS at Nginx), Android cleartext disabled in release builds.
- Logs carry request ids, never tokens or message content; Laravel's exception handler returns generic messages to clients.
- Rate limits: `api` 120/min/user, `auth` 10/min/IP + 5/min/email, `otp` 3/min, `sync` 6/min, `uploads` 20/min, webhooks 600/min/IP.

## User rights
- Data export: `GET /api/v1/profile/export`.
- Account deletion: `DELETE /api/v1/profile` (in-app, as required by Google Play and the App Store) revokes provider tokens, deletes stored files and all rows.
- Disconnect an account with optional deletion of data imported from it.

## Compliance notes (ops / legal)
- Google API Services User Data Policy (Limited Use) and **restricted-scope verification + security assessment** are required before public launch with `gmail.readonly`.
- Microsoft publisher verification recommended for multi-tenant consent.
- India DPDP Act 2023: privacy notice + consent screen (onboarding step 6), purpose limitation, grievance contact, deletion on request.
- Store listings need a privacy policy URL, data-safety (Play) and privacy nutrition labels (App Store).
