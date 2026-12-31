<?php

namespace Tests\Feature;

use App\Contracts\BookingExtractionInterface;
use App\Data\EmailHistoryRange;
use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Push\FcmClient;
use App\Jobs\Notifications\SendPushNotification;
use App\Jobs\Sync\SyncConnectedAccount;
use App\Jobs\SyncGoogleCalendar;
use App\Models\ConnectedAccount;
use App\Models\EventCategory;
use App\Models\IntegrationProvider;
use App\Models\User;
use App\Models\UserDevice;
use App\Services\Accounts\ConnectedAccountRegistrar;
use App\Services\Extraction\Exceptions\ExtractionFailedException;
use App\Services\Extraction\Exceptions\RetryableExtractionException;
use App\Services\Extraction\ExtractionSchema;
use App\Services\Notifications\NotificationService;
use App\Services\Notifications\PushPayloadBuilder;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\URL;
use Tests\TestCase;

class PlatformFeaturesTest extends TestCase
{
    use RefreshDatabase;

    public function test_email_verification_and_password_reset_apply_once(): void
    {
        $user = User::factory()->unverified()->create(['password' => 'original-password']);
        $token = $user->createToken('Feature tests')->plainTextToken;
        $this->withToken($token)->postJson('/api/v1/auth/email/send-code')->assertOk();
        $code = $this->lastMailCode();
        $this->postJson('/api/v1/auth/email/verify', ['code' => $code === '123456' ? '654321' : '123456'])
            ->assertUnprocessable()->assertJsonPath('error.code', 'INVALID_CODE');
        $this->postJson('/api/v1/auth/email/verify', ['code' => $code])->assertOk()->assertJsonPath('data.email_verified', true);
        $this->postJson('/api/v1/auth/forgot-password', ['email' => $user->email])->assertOk();
        $reset = ['email' => $user->email, 'code' => $this->lastMailCode(), 'password' => 'updated-password', 'password_confirmation' => 'updated-password'];
        $this->postJson('/api/v1/auth/reset-password', $reset)->assertOk();
        $this->postJson('/api/v1/auth/reset-password', $reset)->assertGone();
        $this->app['auth']->forgetGuards();
        $this->getJson('/api/v1/auth/me')->assertUnauthorized();
        $this->postJson('/api/v1/auth/login', ['email' => $user->email, 'password' => 'updated-password', 'device_name' => 'Test'])
            ->assertOk()->assertJsonPath('data.user.id', $user->id);
    }

    public function test_document_download_is_signed_and_document_metadata_is_owner_scoped(): void
    {
        config(['booking.documents.disk' => 'local_private']);
        $disk = Storage::fake('local_private');
        $disk->buildTemporaryUrlsUsing(fn ($path, $expires) => URL::temporarySignedRoute('storage.local_private', $expires, ['path' => $path]));
        Queue::fake();
        $user = User::factory()->create();
        $this->withToken($user->createToken('Test')->plainTextToken);
        $upload = $this->postJson('/api/v1/documents/upload', [
            'file' => UploadedFile::fake()->image('ticket.png'),
        ])->assertCreated()->assertJsonPath('data.processing_status', 'uploaded');
        $id = $upload->json('data.id');
        $document = $user->documents()->sole();
        $disk->assertExists($document->path);
        $this->assertStringContainsString('signature=', $upload->json('data.download_url'));

        $other = User::factory()->create()->createToken('Other')->plainTextToken;
        $this->app['auth']->forgetGuards();
        $this->withToken($other)->getJson("/api/v1/documents/{$id}")->assertNotFound();
    }

    public function test_openai_extracts_an_uploaded_ticket_and_creates_the_booking(): void
    {
        config([
            'booking.ai.provider' => 'openai',
            'booking.ai.openai.api_key' => 'fake-openai-key',
            'booking.ai.openai.model' => 'gpt-6.1-terra',
            'booking.documents.disk' => 'local_private',
        ]);
        $disk = Storage::fake('local_private');
        $disk->buildTemporaryUrlsUsing(fn ($path, $expires) => URL::temporarySignedRoute('storage.local_private', $expires, ['path' => $path]));
        Http::preventStrayRequests();
        $booking = [
            ...ExtractionSchema::emptyBooking(),
            'title' => 'Delhi to Mumbai',
            'subcategory' => 'flight',
            'category' => 'travel',
            'provider' => 'Example Airlines',
            'booking_reference' => 'OPEN42',
            'timezone' => 'Asia/Kolkata',
            'start_datetime' => now()->addDays(5)->toIso8601String(),
        ];
        Http::fake(['https://api.openai.com/v1/responses' => Http::response([
            'status' => 'completed',
            'model' => 'gpt-6.1-terra',
            'output' => [
                ['type' => 'reasoning'],
                ['type' => 'message', 'content' => [['type' => 'output_text', 'text' => json_encode([
                    'classification' => 'flight_confirmation',
                    'is_booking' => true,
                    'booking' => $booking,
                    'confidence' => 0.97,
                    'missing_fields' => [],
                    'is_forwarded' => false,
                    'original_sent_at' => null,
                ], JSON_THROW_ON_ERROR)]]],
            ],
            'usage' => ['input_tokens' => 150, 'output_tokens' => 100],
        ])]);

        $owner = User::factory()->create();
        $this->withToken($owner->createToken('Test')->plainTextToken)
            ->postJson('/api/v1/documents/upload', ['file' => UploadedFile::fake()->image('ticket.png')])
            ->assertCreated();

        Http::assertSent(fn ($request) => $request->hasHeader('Authorization', 'Bearer fake-openai-key')
            && $request['model'] === 'gpt-6.1-terra'
            && $request['store'] === false
            && $request['text']['format']['strict'] === true
            && $request['text']['format']['schema']['additionalProperties'] === false
            && $request['input'][0]['content'][1]['type'] === 'input_image'
            && str_starts_with($request['input'][0]['content'][1]['image_url'], 'data:image/png;base64,'));
        $this->assertDatabaseHas('bookings', ['user_id' => $owner->id, 'booking_reference' => 'OPEN42']);
        $this->assertDatabaseHas('extracted_data', [
            'ai_provider' => 'openai', 'model' => 'gpt-6.1-terra',
            'status' => 'valid', 'input_tokens' => 150, 'output_tokens' => 100,
        ]);
    }

    public function test_a_subscription_charge_becomes_a_subscription_with_renewal_reminders(): void
    {
        config([
            'booking.ai.provider' => 'openai',
            'booking.ai.openai.api_key' => 'fake-openai-key',
            'booking.documents.disk' => 'local_private',
        ]);
        Storage::fake('local_private');
        Http::preventStrayRequests();
        $renewal = now()->addDays(30)->startOfMinute();
        Http::fake(['https://api.openai.com/v1/responses' => Http::response([
            'status' => 'completed',
            'output' => [['type' => 'message', 'content' => [['type' => 'output_text', 'text' => json_encode([
                'classification' => 'subscription_confirmation',
                'is_booking' => true,
                'booking' => [
                    ...ExtractionSchema::emptyBooking(),
                    'title' => 'Netflix Premium',
                    'category' => 'subscription',
                    'subcategory' => 'streaming',
                    'provider' => 'Netflix',
                    'booking_reference' => 'NFX-778812',
                    'booking_date' => now()->toDateString(),
                    'start_datetime' => $renewal->toIso8601String(),
                    'timezone' => 'Asia/Kolkata',
                    'price' => 649,
                    'currency' => 'INR',
                    'payment_status' => 'paid',
                    'billing_cycle' => 'monthly',
                ],
                'confidence' => 0.95,
                'missing_fields' => [],
                'is_forwarded' => false,
                'original_sent_at' => null,
            ], JSON_THROW_ON_ERROR)]]]],
        ])]);

        $owner = User::factory()->create();
        $this->withToken($owner->createToken('Test')->plainTextToken)
            ->postJson('/api/v1/documents/upload', ['file' => UploadedFile::fake()->image('receipt.png')])
            ->assertCreated();

        Http::assertSent(fn ($request) => in_array('billing_cycle', $request['text']['format']['schema']['properties']['booking']['required'], true));
        $booking = $owner->bookings()->sole();
        $this->assertSame('subscription', $booking->category->value);
        $this->assertSame('monthly', $booking->metadata['billing_cycle']);
        $this->assertEqualsCanonicalizing([4320, 1440], $owner->reminders()->pluck('offset_minutes')->all());
        $this->assertDatabaseHas('notifications', ['user_id' => $owner->id, 'title' => 'New subscription detected']);

        $this->travelTo($renewal->copy()->addDay());
        $this->artisan('bookings:update-status')->assertSuccessful();
        $this->assertSame('confirmed', $booking->fresh()->booking_status->value);
    }

    public function test_openai_distinguishes_quota_errors_from_refusals(): void
    {
        config(['booking.ai.provider' => 'openai', 'booking.ai.openai.api_key' => 'fake-openai-key']);
        Http::preventStrayRequests();
        Http::fake(['https://api.openai.com/v1/responses' => Http::sequence()
            ->push(['error' => ['code' => 'insufficient_quota']], 429)
            ->push([
                'status' => 'completed',
                'output' => [['type' => 'message', 'content' => [['type' => 'refusal', 'refusal' => 'Test refusal']]]],
            ]),
        ]);
        $extractor = app(BookingExtractionInterface::class);

        try {
            $extractor->extract(['text' => 'Sample booking']);
            $this->fail('Expected a retryable OpenAI response.');
        } catch (RetryableExtractionException $error) {
            $this->assertStringContainsString('429', $error->getMessage());
        }

        $this->expectException(ExtractionFailedException::class);
        $this->expectExceptionMessage('Extraction failed: refusal');
        $extractor->extract(['text' => 'Sample booking']);
    }

    public function test_public_events_are_distinct_from_bookings_and_admin_actions_are_audited(): void
    {
        $admin = User::factory()->create();
        $admin->forceFill(['role' => 'admin'])->save();
        $viewer = User::factory()->create();
        $viewerToken = $viewer->createToken('Viewer')->plainTextToken;
        $this->withToken($viewerToken)->getJson('/api/v1/admin/events')->assertForbidden();

        $this->app['auth']->forgetGuards();
        $this->withToken($admin->createToken('Admin')->plainTextToken);
        $event = $this->postJson('/api/v1/admin/events', [
            'title' => 'Test Technology Conference',
            'start_datetime' => now()->addDays(3)->toIso8601String(),
            'timezone' => 'Asia/Kolkata',
            'city' => 'Mumbai',
            'country' => 'IN',
        ])->assertCreated();
        $id = $event->json('data.id');
        $this->assertDatabaseHas('audit_logs', ['action' => 'admin.request', 'actor_id' => $admin->id]);

        $this->app['auth']->forgetGuards();
        $this->withToken($viewerToken)->getJson("/api/v1/events/{$id}")
            ->assertOk()->assertJsonPath('data.is_booked', false)->assertJsonPath('data.user_booking', null);
        $this->getJson('/api/v1/events/upcoming?country=IN&city=Mumbai')->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/v1/bookings')->assertOk()->assertJsonCount(0, 'data');
        $this->postJson('/api/v1/reminders', ['remindable_type' => 'event', 'remindable_id' => $id, 'offset_minutes' => 60])->assertCreated();
        $this->assertDatabaseCount('bookings', 0);
    }

    public function test_admin_event_changes_notify_interested_users_and_reminder_holders(): void
    {
        $category = EventCategory::query()->create(['slug' => 'technology', 'name' => 'Technology']);
        $fan = User::factory()->create();
        $fan->interests()->attach($category->id);
        $fan->preference()->updateOrCreate([], ['event_city' => 'Mumbai', 'event_country' => 'IN']);
        $admin = User::factory()->create();
        $admin->forceFill(['role' => 'admin'])->save();

        $this->withToken($admin->createToken('Admin')->plainTextToken);
        $id = $this->postJson('/api/v1/admin/events', [
            'title' => 'Mumbai Tech Summit', 'start_datetime' => now()->addDays(5)->toIso8601String(),
            'timezone' => 'Asia/Kolkata', 'city' => 'Mumbai', 'country' => 'IN', 'category_slug' => 'technology',
        ])->assertCreated()->json('data.id');
        $this->assertDatabaseHas('notifications', ['user_id' => $fan->id, 'type' => 'event_recommended', 'title' => 'New event in your interests']);

        $this->app['auth']->forgetGuards();
        $this->withToken($fan->createToken('Fan')->plainTextToken)
            ->postJson('/api/v1/reminders', ['remindable_type' => 'event', 'remindable_id' => $id, 'offset_minutes' => 60])->assertCreated();

        $this->app['auth']->forgetGuards();
        $this->withToken($admin->createToken('Admin again')->plainTextToken)->deleteJson("/api/v1/admin/events/{$id}")->assertOk();
        $this->assertDatabaseHas('notifications', ['user_id' => $fan->id, 'type' => 'event_reminder', 'title' => 'Event cancelled: Mumbai Tech Summit']);
        $this->assertDatabaseMissing('user_reminders', ['user_id' => $fan->id, 'remindable_id' => $id, 'status' => 'scheduled']);
    }

    public function test_expired_google_calendar_access_asks_the_user_to_reconnect(): void
    {
        $user = User::factory()->create();
        $provider = IntegrationProvider::query()->create(['key' => 'google_calendar', 'name' => 'Google Calendar', 'type' => 'calendar']);
        $account = $user->connectedAccounts()->create([
            'integration_provider_id' => $provider->id, 'provider' => 'google_calendar', 'external_account_id' => 'google-expired',
            'email' => 'calendar@example.test', 'status' => 'active', 'sync_enabled' => true,
        ]);
        $account->credential()->create(['access_token' => 'stale-token', 'expires_at' => now()->subMinute()]);
        $calendar = $user->calendars()->create([
            'connected_account_id' => $account->id, 'provider' => 'google_calendar', 'external_calendar_id' => 'primary',
        ]);
        Http::preventStrayRequests();

        SyncGoogleCalendar::dispatchSync($calendar->id);

        $this->assertSame('reauth_required', $account->fresh()->status->value);
        $notification = $user->appNotifications()->where('type', 'account_reauth_required')->sole();
        $this->assertSame('Reconnect Google Calendar (calendar@example.test)', $notification->title);
        $this->assertSame('/calendars', $notification->data['route']);
    }

    public function test_google_calendar_sync_updates_only_the_calendar_and_filters_ownership(): void
    {
        $user = User::factory()->create();
        $provider = IntegrationProvider::query()->create(['key' => 'google_calendar', 'name' => 'Google Calendar', 'type' => 'calendar']);
        $account = $user->connectedAccounts()->create([
            'integration_provider_id' => $provider->id, 'provider' => 'google_calendar', 'external_account_id' => 'google-test',
            'email' => 'calendar@example.test', 'status' => 'active', 'sync_enabled' => true,
        ]);
        $account->credential()->create(['access_token' => 'calendar-access-token', 'expires_at' => now()->addHour()]);
        $calendar = $user->calendars()->create([
            'connected_account_id' => $account->id, 'provider' => 'google_calendar', 'external_calendar_id' => 'primary',
        ]);
        $start = now()->addDay();
        Http::preventStrayRequests();
        Http::fake(['https://www.googleapis.com/calendar/v3/calendars/primary/events*' => Http::sequence()
            ->push(['timeZone' => 'Asia/Kolkata', 'items' => [['id' => 'meeting-1', 'summary' => 'Consultation', 'start' => ['dateTime' => $start->toIso8601String()]]]])
            ->push(['timeZone' => 'Asia/Kolkata', 'items' => []])]);

        SyncGoogleCalendar::dispatchSync($calendar->id);
        $this->withToken($user->createToken('Owner')->plainTextToken);
        $this->getJson('/api/v1/calendars')->assertOk()->assertJsonPath('data.0.email', 'calendar@example.test');
        $range = '/api/v1/calendar?from='.now()->toDateString().'&to='.now()->addDays(3)->toDateString();
        $this->getJson($range)->assertOk()->assertJsonPath('data.0.kind', 'calendar_entry');
        $this->getJson('/api/v1/connected-accounts')->assertJsonCount(0, 'data');

        $other = User::factory()->create()->createToken('Other')->plainTextToken;
        $this->app['auth']->forgetGuards();
        $this->withToken($other)->getJson($range)->assertOk()->assertJsonCount(0, 'data');
        SyncGoogleCalendar::dispatchSync($calendar->id);
        $this->assertDatabaseCount('calendar_events', 0);
        $this->assertDatabaseCount('bookings', 0);
    }

    public function test_outlook_webhook_checks_the_subscription_secret_and_accepts_validation_handshake(): void
    {
        Queue::fake();
        $user = User::factory()->create();
        $provider = IntegrationProvider::query()->create(['key' => 'outlook', 'name' => 'Outlook', 'type' => 'email']);
        $account = ConnectedAccount::query()->create([
            'user_id' => $user->id, 'provider' => 'outlook', 'integration_provider_id' => $provider->id,
            'email' => 'outlook@example.test', 'external_account_id' => 'outlook-test', 'status' => 'active', 'sync_enabled' => true,
        ]);
        $account->subscriptions()->create(['provider' => 'outlook', 'provider_subscription_id' => 'subscription-id', 'client_state' => 'test-subscription-secret']);
        $this->postJson('/api/v1/webhooks/outlook?validationToken=graph-validation')->assertOk()->assertContent('graph-validation');
        $this->postJson('/api/v1/webhooks/outlook', ['value' => [['subscriptionId' => 'subscription-id', 'clientState' => 'incorrect']]])->assertAccepted();
        Queue::assertNothingPushed();
        $this->postJson('/api/v1/webhooks/outlook', ['value' => [['subscriptionId' => 'subscription-id', 'clientState' => 'test-subscription-secret']]])->assertAccepted();
        Queue::assertPushed(SyncConnectedAccount::class, fn ($job) => $job->accountId === $account->id);
    }

    public function test_gmail_oauth_saves_the_mailbox_cursor_before_fetching_new_messages(): void
    {
        config([
            'services.google.client_id' => 'test-google-client',
            'services.google.client_secret' => 'test-google-secret',
            'services.google.redirect' => 'https://booking.example.test/api/v1/oauth/google/callback',
            'services.google.pubsub_topic' => null,
        ]);
        Http::preventStrayRequests();
        Http::fake([
            'https://oauth2.googleapis.com/token' => Http::response([
                'access_token' => 'test-access', 'refresh_token' => 'test-refresh', 'expires_in' => 3600,
            ]),
            'https://gmail.googleapis.com/gmail/v1/users/me/profile' => Http::response([
                'emailAddress' => 'gmail@example.test', 'historyId' => '1200',
            ]),
            // The first incremental sync runs right after connecting; nothing new yet.
            'https://gmail.googleapis.com/gmail/v1/users/me/history*' => Http::response(['historyId' => '1200']),
        ]);
        $user = User::factory()->create();
        $authorization = $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/connected-accounts/gmail/connect')->assertOk();
        $authorizationUrl = $authorization->json('data.authorization_url');
        $this->assertStringContainsString('code_challenge_method=S256', $authorizationUrl);
        $this->assertStringNotContainsString('test-google-secret', $authorizationUrl);

        $callback = '/api/v1/oauth/google/callback?code=test-code&state='.$authorization->json('data.state');
        $this->get($callback)->assertRedirectContains('status=success');
        $this->get($callback)->assertRedirectContains('error=invalid_state');
        $account = $user->connectedAccounts()->sole();
        $this->assertNotNull($account->cursor_established_at);
        $this->assertSame('1200', $account->cursor('gmail_history_id')->cursor_value);
        $this->assertDatabaseCount('source_messages', 0);
        // Synced once straight away, so the app shows "Last sync" instead of "Not synced yet".
        $this->assertNotNull($account->last_synced_at);
        $this->assertDatabaseHas('sync_logs', ['connected_account_id' => $account->id, 'trigger' => 'initial', 'status' => 'success']);
        Http::assertSentCount(3);
    }

    public function test_gmail_oauth_without_the_read_permission_says_so(): void
    {
        config([
            'services.google.client_id' => 'test-google-client',
            'services.google.client_secret' => 'test-google-secret',
            'services.google.redirect' => 'https://booking.example.test/api/v1/oauth/google/callback',
        ]);
        Http::preventStrayRequests();
        Http::fake([
            // The person unticked "Read your email" on Google's consent screen.
            'https://oauth2.googleapis.com/token' => Http::response([
                'access_token' => 'test-access', 'refresh_token' => 'test-refresh', 'expires_in' => 3600,
                'scope' => 'openid https://www.googleapis.com/auth/userinfo.email',
            ]),
        ]);
        $user = User::factory()->create();
        $state = $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/connected-accounts/gmail/connect')->json('data.state');

        $this->get("/api/v1/oauth/google/callback?code=test-code&state={$state}")
            ->assertRedirectContains('status=error')->assertRedirectContains('error=scope_missing');
        $this->assertDatabaseCount('connected_accounts', 0);
    }

    public function test_mailbox_history_lists_all_pages_using_provider_date_filters(): void
    {
        $user = User::factory()->create();
        $registrar = app(ConnectedAccountRegistrar::class);
        $providers = app(EmailProviderManager::class);
        $range = new EmailHistoryRange(
            CarbonImmutable::parse('2026-11-14T18:30:00Z'),
            CarbonImmutable::parse('2026-11-15T18:30:00Z'),
        );
        $gmailUrl = 'https://gmail.googleapis.com/gmail/v1/users/me/messages';
        $outlookUrl = "https://graph.microsoft.com/v1.0/me/mailFolders('inbox')/messages";
        Http::preventStrayRequests();
        Http::fake([
            $gmailUrl.'*' => Http::sequence()
                ->push(['messages' => [['id' => 'gmail-first']], 'nextPageToken' => 'second'])
                ->push(['messages' => [['id' => 'gmail-second']]]),
            $outlookUrl.'*' => Http::sequence()
                ->push(['value' => [['id' => 'outlook-first']], '@odata.nextLink' => $outlookUrl.'?$skip=200'])
                ->push(['value' => [['id' => 'outlook-second']]]),
        ]);

        foreach (['gmail', 'outlook'] as $provider) {
            $account = $registrar->register($user->id, $provider, [
                'external_id' => $provider.'-account',
                'email' => $provider.'@example.test',
            ], ['access_token' => 'test-access']);
            $this->assertSame(
                [$provider.'-first', $provider.'-second'],
                iterator_to_array($providers->forAccount($account)->fetchHistory($account, $range)),
            );
            $this->assertNull($account->refresh()->cursor_established_at);
        }

        $requests = Http::recorded()->map(fn (array $pair) => $pair[0]->url())->all();
        $this->assertCount(4, $requests);
        parse_str((string) parse_url($requests[0], PHP_URL_QUERY), $gmailQuery);
        $this->assertSame('INBOX', $gmailQuery['labelIds']);
        $this->assertSame("after:{$range->start->timestamp} before:{$range->endExclusive->timestamp}", $gmailQuery['q']);
        parse_str((string) parse_url($requests[1], PHP_URL_QUERY), $gmailNext);
        $this->assertSame('second', $gmailNext['pageToken']);
        parse_str((string) parse_url($requests[2], PHP_URL_QUERY), $outlookQuery);
        $this->assertSame('receivedDateTime ge 2026-11-14T18:30:00Z and receivedDateTime lt 2026-11-15T18:30:00Z', $outlookQuery['$filter']);
        $this->assertSame($outlookUrl.'?$skip=200', $requests[3]);
    }

    public function test_push_delivery_targets_registered_user_devices_and_skips_delivered_tokens(): void
    {
        config([
            'services.firebase.project_id' => 'test-project',
            'services.firebase.credentials' => json_encode([
                'client_email' => 'test@example.test',
                'private_key' => 'unused-test-value',
            ], JSON_THROW_ON_ERROR),
        ]);
        Cache::put(FcmClient::TOKEN_CACHE_KEY, 'fake-access-token', 60);
        Queue::fake();
        Http::preventStrayRequests();
        Http::fake([
            'https://fcm.googleapis.com/v1/projects/test-project/messages:send' => fn ($request) => match ($request['message']['token']) {
                'valid-owner-token' => Http::response(['name' => 'projects/test-project/messages/test']),
                'expired-owner-token' => Http::response(['error' => [
                    'status' => 'NOT_FOUND',
                    'details' => [['errorCode' => 'UNREGISTERED']],
                ]], 404),
            },
        ]);

        $owner = User::factory()->create();
        $other = User::factory()->create();
        $this->withToken($owner->createToken('Device')->plainTextToken);
        foreach (['valid-owner-token', 'expired-owner-token'] as $token) {
            $this->postJson('/api/v1/devices', ['fcm_token' => $token, 'platform' => 'android'])->assertOk();
        }
        $other->devices()->create([
            'fcm_token' => 'other-user-token',
            'token_hash' => UserDevice::hashToken('other-user-token'),
            'platform' => 'ios',
            'last_seen_at' => now(),
        ]);

        $notification = app(NotificationService::class)->send(
            $owner, 'booking_detected', 'Booking detected', data: ['route' => '/bookings/42'],
        );
        $job = new SendPushNotification($notification->id);
        $fcm = app(FcmClient::class);
        $payloads = app(PushPayloadBuilder::class);
        $job->handle($fcm, $payloads);
        $job->handle($fcm, $payloads);

        Http::assertSentCount(2);
        Http::assertNotSent(fn ($request) => $request['message']['token'] === 'other-user-token');
        Http::assertSent(fn ($request) => $request['message']['token'] === 'valid-owner-token'
            && $request['message']['data']['route'] === '/bookings/42'
            && $request['message']['android']['notification']['channel_id'] === 'booking_updates'
            && $request['message']['android']['notification']['tag'] === 'booking-notification-'.$notification->id);
        $this->assertDatabaseHas('notification_logs', ['notification_id' => $notification->id, 'status' => 'sent']);
        $this->assertDatabaseMissing('user_devices', ['token_hash' => UserDevice::hashToken('expired-owner-token')]);
    }

    private function lastMailCode(): string
    {
        $message = Mail::mailer()->getSymfonyTransport()->messages()->last()->getOriginalMessage();
        $this->assertMatchesRegularExpression('/\b[0-9]{6}\b/', $message->getTextBody());
        preg_match('/\b[0-9]{6}\b/', $message->getTextBody(), $matches);

        return $matches[0];
    }
}
