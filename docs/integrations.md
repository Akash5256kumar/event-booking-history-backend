# Provider configuration

Use separate staging and production credentials. Keep backend secrets in the deployment environment and mobile OAuth client identifiers in build configuration.

| Provider | Configuration and verification |
| --- | --- |
| Gmail | Set `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` and `GOOGLE_REDIRECT_URI`. Enable Gmail API and grant the app the read-only Gmail scope. The connection saves the current history cursor. Verify with a booking email sent after connection. |
| Gmail Pub/Sub | Set `GOOGLE_PUBSUB_TOPIC`, `GOOGLE_PUBSUB_AUDIENCE` and `GOOGLE_PUBSUB_SERVICE_ACCOUNT`. Configure authenticated push to `/api/v1/webhooks/gmail` and enable Gmail publishing to the topic. Test message delivery and replay of the same message ID. |
| Outlook | Register a Microsoft web OAuth client, set `MICROSOFT_CLIENT_ID`, `MICROSOFT_CLIENT_SECRET`, `MICROSOFT_REDIRECT_URI` and `MICROSOFT_WEBHOOK_URL`. Grant delegated `Mail.Read` and `User.Read`. Graph notifications target `/api/v1/webhooks/outlook` and its `/lifecycle` endpoint. |
| Google Calendar | Enable Google Calendar API and set `GOOGLE_CALENDAR_REDIRECT_URI` to `/api/v1/oauth/google-calendar/callback` on the deployed hostname. Authorization is separate from Gmail. The app reads the primary calendar and refreshes a date window from 31 days ago through 90 days ahead. |
| Google Sign-In | Configure server and native Google OAuth apps. Set backend `GOOGLE_IOS_CLIENT_ID` and `GOOGLE_ANDROID_CLIENT_ID` as applicable, and build Flutter with `GOOGLE_SIGN_IN_ENABLED=true`, the server client ID, and the iOS client ID where applicable. Configure the reversed iOS client ID URL scheme in the release target. |
| Apple Sign-In | Set `APPLE_CLIENT_ID` to the registered audience, enable Sign in with Apple for the iOS app identifier and target, and build with `APPLE_SIGN_IN_ENABLED=true`. |
| Anthropic | Set `AI_PROVIDER=anthropic`, `AI_API_KEY`, and an enabled `AI_MODEL`. Sandbox extraction uses the heuristic provider. Confirm the application’s email-data policies before enabling production use. |
| Ticketmaster and PredictHQ | Set `TICKETMASTER_API_KEY` or `PREDICTHQ_ACCESS_TOKEN` and run `php artisan events:sync PROVIDER`. Check available cities and categories with the issued credentials. Organizer entries and CSV import are available through the admin API. |
| Firebase Cloud Messaging | Set `FIREBASE_PROJECT_ID` and `FIREBASE_CREDENTIALS` on the server. Configure Firebase for the mobile package IDs and provision APNs for iOS. Build with `FIREBASE_ENABLED=true` and platform Firebase config or explicit `FIREBASE_*` Dart defines. The current Firebase SDK pins keep Google Sign-In compatible on iOS. Device registration uses FCM registration tokens. |
| Private documents | Set `DOCUMENTS_DISK=s3` and configure an application role or credentials, bucket, and region. Confirm public access is disabled and signed links expire. Local storage can serve signed downloads through Laravel. |
| Verification mail | Configure a mail transport and verified sender for staging and production. Local builds can use the log mailer. |

The sandbox uses synthetic mailbox files and the same authenticated API, sync and booking pipeline as a live connection. Gmail and Outlook sandbox connections are enabled only in local or testing environments. Live provider validation requires credentials and any applicable provider permissions.

Provider references: [Gmail incremental sync](https://developers.google.com/workspace/gmail/api/guides/sync), [Pub/Sub authenticated push](https://docs.cloud.google.com/pubsub/docs/authenticate-push-subscriptions), [Microsoft Graph delta queries](https://learn.microsoft.com/en-us/graph/delta-query-messages), [Google Calendar entries](https://developers.google.com/workspace/calendar/api/v3/reference/events/list), [FCM direct-send identifiers](https://firebase.google.com/docs/cloud-messaging/migrate/tokens-to-fids).
