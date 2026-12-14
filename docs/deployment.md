# Deployment guide

Environments: **local** (native or Docker), **staging**, **production**. Staging mirrors production with its own Google/Microsoft OAuth clients, Pub/Sub topic, Firebase project and S3 bucket.

## 1. Backend server (Ubuntu 24.04 LTS)

```bash
sudo apt update && sudo apt install -y nginx mysql-server redis-server unzip git supervisor certbot python3-certbot-nginx
sudo add-apt-repository ppa:ondrej/php -y && sudo apt install -y php8.4-fpm php8.4-{mysql,redis,mbstring,xml,curl,zip,intl,bcmath,gd}
curl -sS https://getcomposer.org/installer | php && sudo mv composer.phar /usr/local/bin/composer

sudo mkdir -p /var/www/booking && sudo chown $USER /var/www/booking
git clone <repo> /var/www/booking && cd /var/www/booking/backend
composer install --no-dev --optimize-autoloader
cp .env.example .env   # fill from the secrets manager — never commit
php artisan key:generate   # once per environment; rotating APP_KEY makes encrypted tokens unreadable
php artisan migrate --force
php artisan db:seed --class=ReferenceDataSeeder --force
php artisan config:cache && php artisan route:cache && php artisan event:cache
sudo chown -R www-data:www-data storage bootstrap/cache
```

Production `.env` essentials: `APP_ENV=production`, `APP_DEBUG=false`, `APP_URL=https://api.example.com`, `QUEUE_CONNECTION=redis`, `CACHE_STORE=redis`, `SESSION_DRIVER=redis`, `DOCUMENTS_DISK=s3`, AWS keys (or instance role), `AI_PROVIDER=anthropic` + `AI_API_KEY`, Google/Microsoft/Firebase/Ticketmaster/PredictHQ credentials, `SANDBOX_INTEGRATIONS=false`.

### Nginx (`/etc/nginx/sites-available/booking`)
```nginx
server {
    server_name api.example.com;
    root /var/www/booking/backend/public;
    index index.php;
    client_max_body_size 12m;
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
    add_header X-Content-Type-Options nosniff;
    location / { try_files $uri $uri/ /index.php?$query_string; }
    location ~ \.php$ {
        fastcgi_pass unix:/run/php/php8.4-fpm.sock;
        fastcgi_param SCRIPT_FILENAME $realpath_root$fastcgi_script_name;
        include fastcgi_params;
    }
    location ~ /\.(?!well-known).* { deny all; }
}
```
```bash
sudo ln -s /etc/nginx/sites-available/booking /etc/nginx/sites-enabled/ && sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d api.example.com     # SSL + auto-renew
```

### Queue workers (Supervisor `/etc/supervisor/conf.d/booking-worker.conf`)
```ini
[program:booking-worker]
command=php /var/www/booking/backend/artisan queue:work redis --queue=high,default,ai,low --tries=5 --backoff=10,60,300 --max-time=3600
numprocs=3
process_name=%(program_name)s_%(process_num)02d
user=www-data
autostart=true
autorestart=true
stopwaitsecs=3600
stdout_logfile=/var/log/booking-worker.log
```
`sudo supervisorctl reread && sudo supervisorctl update`. After each deploy: `php artisan queue:restart`.

### Scheduler (cron for www-data)
```
* * * * * cd /var/www/booking/backend && php artisan schedule:run >> /dev/null 2>&1
```

### Backups, logs, monitoring
- MySQL: nightly `mysqldump --single-transaction` (or managed snapshots), encrypted, 30-day retention, restore tested monthly.
- Logs: `LOG_STACK=daily` (14 days) + `logrotate` for worker logs.
- Monitoring: `/up` health endpoint for uptime checks; alert on `failed_jobs` growth (admin API `GET /admin/failed-jobs`), sync failure rate (`sync_logs`), queue depth (`redis-cli llen queues:ai`), and expiring subscriptions (`accounts:renew-subscriptions` output).

### Deploy script (zero-downtime-ish)
```bash
cd /var/www/booking && git pull --ff-only
cd backend && composer install --no-dev --optimize-autoloader
php artisan migrate --force && php artisan config:cache && php artisan route:cache && php artisan event:cache
php artisan queue:restart && sudo systemctl reload php8.4-fpm
```

## 2. External service URLs to register

| Service | Value |
|---|---|
| Google OAuth redirect (Gmail) | `https://api.example.com/api/v1/oauth/google/callback` |
| Google OAuth redirect (Calendar) | `https://api.example.com/api/v1/oauth/google-calendar/callback` |
| Pub/Sub push endpoint | `https://api.example.com/api/v1/webhooks/gmail` (OIDC auth, audience = same URL) |
| Microsoft redirect URI (Web platform) | `https://api.example.com/api/v1/oauth/microsoft/callback` |
| Graph notification URL | `https://api.example.com/api/v1/webhooks/outlook` |
| Graph lifecycle URL | `https://api.example.com/api/v1/webhooks/outlook/lifecycle` |
| Mobile deep link | `bookinghub://oauth-complete` (configurable `MOBILE_APP_SCHEME`) |

Provider setup steps: [Provider configuration](integrations.md).

## 3. Mobile release

### Android
1. Create an upload keystore: `keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`.
2. Create `mobile/android/key.properties` (git-ignored) with `storePassword`, `keyPassword`, `keyAlias` and `storeFile`. Gradle loads it into the release signing configuration. Set optional Gradle properties `bookingApplicationId` and `bookingAppName` for the store package and device label.
3. Put `google-services.json` (Firebase) in `android/app/` (git-ignored).
4. `flutter build appbundle --release --dart-define=API_BASE_URL=https://api.example.com/api/v1 --dart-define=FIREBASE_ENABLED=true --dart-define=APP_VERSION=1.0.0` and upload to Play Console (internal testing track first).
5. Play Console: Data safety form, privacy policy URL, account deletion URL/in-app path (Profile → Data management → Delete account), content rating, target audience.

### iOS
1. Apple Developer: bundle id `com.solutionbowl.bookingHub` (or your configured id), capabilities Push Notifications + Sign in with Apple; APNs key uploaded to Firebase.
2. `GoogleService-Info.plist` into `ios/Runner/` (git-ignored); reversed client id URL scheme for Google Sign-In.
3. `flutter build ipa --release --dart-define=...` then upload with Xcode Organizer / Transporter.
4. App Store Connect: privacy nutrition labels, privacy policy URL, in-app account deletion (required), Sign in with Apple offered alongside Google.

## 4. Staging
Separate `api-staging.example.com`, database, Redis, S3 bucket, OAuth clients (test users only for Gmail restricted scope until verification), Firebase project, and `AI_PROVIDER=anthropic` with a spend-capped key. Mobile staging build uses `--dart-define=API_BASE_URL=https://api-staging.example.com/api/v1` and a different application id suffix (`.staging`).
