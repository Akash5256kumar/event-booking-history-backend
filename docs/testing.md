# Testing

## Laravel

From `backend/`, run:

```sh
vendor/bin/phpunit
vendor/bin/pint --test
php artisan route:list --path=api/v1
CACHE_STORE=array php artisan schedule:list
```

The local PHPUnit configuration uses an in-memory SQLite database, a synchronous queue, a mail array transport, and a cache array store. The test suite covers timestamp filtering and repeat sync, account ownership, verification and password reset, document ownership and signed URL generation, event and booking separation, admin role enforcement and audit records, Outlook webhook secret validation, and mocked Google Calendar synchronization.

## Flutter

From `mobile/`, run:

```sh
bash tool/codegen.sh
flutter analyze --no-pub
flutter test --no-pub
```

The widget suite exercises authentication navigation and opening an imported booking from the bookings tab. Use the root README’s sandbox walkthrough to test the mobile client and backend together on an emulator. A release candidate still needs signed-platform and live-provider acceptance checks with the credentials for its environment.

## CI

The backend workflow covers SQLite and MySQL. The mobile workflow runs code generation, analysis, tests, an Android debug build and an iOS simulator build. Review workflow checks on a pushed commit for server-side CI results.
