# Booking Hub

Booking Hub keeps personal bookings and public event discovery in separate views. Connect Gmail or Outlook to pick up new booking messages, upload a ticket, or browse public events by market.

## Run the sandbox

In `backend/.env`, use local settings. Keep any existing database settings if you already have a dedicated development database. The following settings run the demo without provider credentials or a queue worker.

```dotenv
APP_ENV=local
APP_URL=http://localhost:8000
DB_CONNECTION=sqlite
QUEUE_CONNECTION=sync
CACHE_STORE=file
SESSION_DRIVER=file
SANDBOX_INTEGRATIONS=true
AI_PROVIDER=heuristic
MAIL_MAILER=log
```

From the repository root, install the backend dependencies and create the local database file.

```sh
cd backend
composer install
cp -n .env.example .env
touch database/database.sqlite
```

Use `php artisan key:generate` once if the new environment has an empty `APP_KEY`. Keep your existing key if the database already holds encrypted records. Remove any MySQL-specific `DB_URL` or `DB_DATABASE` setting before using the default SQLite file.

```sh
php artisan migrate
php artisan db:seed --class=ReferenceDataSeeder
php artisan serve --host=0.0.0.0 --port=8000
```

In a second terminal:

```sh
cd mobile
flutter pub get
bash tool/codegen.sh
flutter run --dart-define=API_BASE_URL=http://localhost:8000/api/v1
```

For Android Emulator set the base URL to `http://10.0.2.2:8000/api/v1` and set `APP_URL=http://10.0.2.2:8000` in the backend environment so browser and document links are reachable from the emulator.

1. Register, finish onboarding, and connect Gmail or Outlook. In sandbox mode the account displays a Sandbox label.
2. Find the account ID in the JSON response from authenticated `GET /api/v1/connected-accounts`.
3. From `backend/`, run `php artisan sandbox:booking-email ACCOUNT_ID`.
4. Tap **Sync now**, then open **My bookings**. The synthetic flight appears under **Upcoming**.
5. To verify email in this local environment, use the code written by the log mailer in the backend’s configured log. Use a real mail transport for staging and production.

## Engineering guides

- [Project status](PROJECT_STATUS.md)
- [Product specification](docs/PRODUCT_SPEC.md) and [API contract](docs/CONTRACTS.md)
- [Architecture](docs/architecture.md) and [database design](docs/database-design.md)
- [Provider configuration](docs/integrations.md)
- [Testing](docs/testing.md)
- [Deployment](docs/deployment.md) and [security](docs/security.md)
