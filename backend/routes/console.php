<?php

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Jobs\Accounts\RenewAccountSubscription;
use App\Jobs\Processing\ProcessSourceRecord;
use App\Jobs\Sync\SyncConnectedAccount;
use App\Jobs\SyncGoogleCalendar;
use App\Models\Booking;
use App\Models\ConnectedAccount;
use App\Models\ConnectedCalendar;
use App\Models\RawIngestionRecord;
use App\Models\SourceRecord;
use App\Models\SyncLog;
use App\Models\VerificationCode;
use App\Models\WebhookReceipt;
use App\Services\Bookings\BookingLifecycle;
use App\Services\Bookings\BookingUpsertService;
use App\Services\Events\EventSyncService;
use App\Services\Reminders\ReminderDispatcher;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Schedule;
use Illuminate\Support\Str;

Artisan::command('accounts:poll', function (): void {
    ConnectedAccount::query()->syncable()->whereIn('provider', ['gmail', 'outlook', 'zoho'])->whereNotNull('cursor_established_at')
        ->select('id')->eachById(fn (ConnectedAccount $account) => SyncConnectedAccount::dispatch($account->id, 'scheduled'));
})->purpose('Queue incremental Gmail, Outlook and Zoho Mail synchronization');

Artisan::command('accounts:renew-subscriptions', function (): void {
    ConnectedAccount::query()->syncable()->where('is_sandbox', false)->whereNotNull('cursor_established_at')
        ->whereIn('provider', ['gmail', 'outlook'])
        ->whereDoesntHave('subscriptions', fn ($query) => $query->where('status', 'active')->where('expires_at', '>', now()->addDays(2)))
        ->select('id')->eachById(fn (ConnectedAccount $account) => RenewAccountSubscription::dispatch($account->id));
})->purpose('Renew expiring or missing mailbox subscriptions');

Artisan::command('calendars:poll', function (): void {
    ConnectedCalendar::query()->where('sync_enabled', true)->where('provider', 'google_calendar')
        ->select('id')->eachById(fn (ConnectedCalendar $calendar) => SyncGoogleCalendar::dispatch($calendar->id));
})->purpose('Queue authorized Google Calendar synchronization');

Artisan::command('events:sync {provider?}', function (EventSyncService $events): void {
    $providers = ['ticketmaster', 'predicthq', 'allevents', 'manual'];
    $requested = $this->argument('provider');
    if ($requested !== null && ! in_array($requested, $providers, true)) {
        throw new InvalidArgumentException('Unknown event provider.');
    }
    foreach ($requested === null ? $providers : [$requested] as $provider) {
        $this->info($events->sync($provider)->summary());
    }
})->purpose('Synchronize and verify public events');

Artisan::command('bookings:update-status', function (BookingLifecycle $lifecycle, BookingUpsertService $bookings): void {
    Booking::query()->whereIn('booking_status', [BookingStatus::Confirmed, BookingStatus::Modified, BookingStatus::Active])
        // A renewal date passing does not end a subscription; only a cancellation does.
        ->where('category', '!=', BookingCategory::Subscription->value)
        ->where('needs_verification', false)->where('start_datetime', '<=', now())
        ->eachById(function (Booking $booking) use ($lifecycle, $bookings): void {
            $status = $lifecycle->targetStatus($booking);
            if ($status !== null) {
                $bookings->transitionStatus($booking, $status, 'Booking timeline advanced');
            }
        });
})->purpose('Advance active and completed bookings');

Artisan::command('reminders:dispatch', function (ReminderDispatcher $reminders): void {
    $this->info((string) $reminders->dispatchDue());
})->purpose('Deliver due booking and event reminders');

Artisan::command('privacy:purge', function (): void {
    RawIngestionRecord::query()->whereNull('purged_at')->where('expires_at', '<=', now())->update([
        'body' => null, 'attachments_meta' => null, 'purged_at' => now(),
    ]);
    VerificationCode::query()->where('expires_at', '<=', now()->subDay())->delete();
    WebhookReceipt::query()->where('received_at', '<=', now()->subDays(30))->delete();
    SyncLog::query()->where('created_at', '<=', now()->subDays((int) config('booking.privacy.sync_log_retention_days')))->delete();
})->purpose('Purge expired raw content and integration receipts');

Artisan::command('extractions:recover-pending', function (): void {
    SourceRecord::query()->where('status', 'pending')->where('created_at', '<=', now()->subMinutes(5))
        ->select('id')->eachById(fn (SourceRecord $source) => ProcessSourceRecord::dispatch($source->id));
})->purpose('Queue extraction for pending sources left behind by an interrupted enqueue');

Artisan::command('sandbox:booking-email {account}', function (): void {
    if (! config('integrations.sandbox') || ! app()->environment(['local', 'testing'])) {
        throw new RuntimeException('Sandbox email is disabled.');
    }
    $account = ConnectedAccount::query()->where('is_sandbox', true)->whereNotNull('cursor_established_at')->findOrFail($this->argument('account'));
    $inbox = config('integrations.sandbox_inbox_path').'/'.$account->id;
    $id = (string) Str::uuid();
    $reference = strtoupper(Str::random(8));
    $departure = now()->addDays(5)->toIso8601String();
    File::ensureDirectoryExists($inbox);
    File::put("{$inbox}/{$id}.json", json_encode([
        'subject' => 'Flight booking confirmed',
        'from' => 'Sandbox Airlines <tickets@example.test>',
        'received_at' => now()->toIso8601String(),
        'text' => "Booking reference: {$reference}\nAirline: Sandbox Airlines\nDeparture: {$departure}\nOrigin: Delhi\nDestination: Mumbai",
    ], JSON_THROW_ON_ERROR));
    $this->info("Added sandbox booking email {$reference} to account {$account->id}.");
})->purpose('Add an eligible synthetic booking email to a connected sandbox mailbox');

$mailboxPollMinutes = max(1, min(60, (int) config('booking.sync.fallback_poll_minutes')));
$mailboxPollSchedule = $mailboxPollMinutes === 60 ? '0 * * * *' : "*/{$mailboxPollMinutes} * * * *";
Schedule::command('accounts:poll')->cron($mailboxPollSchedule)->withoutOverlapping();
Schedule::command('accounts:renew-subscriptions')->hourly()->withoutOverlapping();
Schedule::command('calendars:poll')->hourly()->withoutOverlapping();
Schedule::command('events:sync')->everySixHours()->withoutOverlapping();
Schedule::command('bookings:update-status')->everyFiveMinutes()->withoutOverlapping();
Schedule::command('reminders:dispatch')->everyMinute()->withoutOverlapping();
Schedule::command('extractions:recover-pending')->everyFifteenMinutes()->withoutOverlapping();
Schedule::command('privacy:purge')->daily()->withoutOverlapping();
