<?php

namespace Tests\Feature;

use App\Models\ConnectedAccount;
use App\Models\User;
use App\Models\UserNotification;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Str;
use Tests\TestCase;

class BookingFlowTest extends TestCase
{
    use RefreshDatabase;

    public function test_history_import_respects_dates_and_preserves_the_incremental_cursor(): void
    {
        $inbox = sys_get_temp_dir().'/booking-history-'.Str::uuid();
        config([
            'integrations.sandbox' => true,
            'integrations.sandbox_inbox_path' => $inbox,
            'booking.ai.provider' => 'heuristic',
            'services.google.client_id' => null,
        ]);
        $this->travelTo(CarbonImmutable::parse('2026-12-15 10:00', 'Asia/Kolkata'));
        $user = User::factory()->create();
        $this->withToken($user->createToken('History test')->plainTextToken);
        Mail::fake();

        try {
            $this->postJson('/api/v1/connected-accounts/gmail/connect')->assertOk();
            $account = $user->connectedAccounts()->sole();
            $base = "/api/v1/connected-accounts/{$account->id}";
            $depart = now()->addDays(5)->toIso8601String();
            foreach ([
                'WEEK01' => '2026-12-09T00:00:00+05:30',
                'WEEK02' => '2026-12-08T23:59:59+05:30',
                'PAST01' => '2026-11-16T00:00:00+05:30',
                'PAST02' => '2026-11-15T23:59:59+05:30',
                'PAST03' => '2026-11-15T00:00:00+05:30',
                'PAST04' => '2026-11-14T23:59:59+05:30',
            ] as $reference => $received) {
                File::put("{$inbox}/{$account->id}/{$reference}.json", json_encode([
                    'from' => 'Example Airlines <tickets@example.test>',
                    'subject' => 'Flight booking confirmed',
                    'text' => "Booking reference: {$reference}\nAirline: Example Airlines\nDeparture: {$depart}\nOrigin: Delhi\nDestination: Mumbai\nBooked on: 2026-11-14",
                    'received_at' => $received,
                ], JSON_THROW_ON_ERROR));
            }

            $this->postJson("$base/sync")->assertAccepted();
            $cursor = $account->cursor('sandbox_seen')->cursor_value;
            $this->assertDatabaseCount('bookings', 0);

            $this->postJson("$base/sync-history", ['period' => 'last_7_days'])->assertAccepted();
            $this->assertDatabaseHas('bookings', ['booking_reference' => 'WEEK01']);
            $this->assertDatabaseMissing('bookings', ['booking_reference' => 'WEEK02']);
            $this->getJson('/api/v1/notifications')->assertOk()
                ->assertJsonFragment(['type' => 'history_import_completed', 'title' => 'Your email history is ready']);
            $this->assertStringContainsString('1 new booking was added', UserNotification::query()->where('type', 'history_import_completed')->sole()->body);
            $this->assertSame('/bookings', UserNotification::query()->where('type', 'history_import_completed')->sole()->data['route']);
            Mail::assertSentCount(1);

            $this->postJson("$base/sync-history", ['period' => 'last_30_days'])->assertAccepted();
            $this->assertDatabaseHas('bookings', ['booking_reference' => 'PAST01']);
            $this->assertDatabaseHas('bookings', ['booking_reference' => 'WEEK02']);
            $this->assertDatabaseCount('bookings', 3);

            $range = ['period' => 'custom', 'start_date' => '2026-11-15', 'end_date' => '2026-11-15'];
            $this->postJson("$base/sync-history", $range)->assertAccepted();
            $this->assertDatabaseHas('bookings', ['booking_reference' => 'PAST02']);
            $this->assertDatabaseHas('bookings', ['booking_reference' => 'PAST03']);
            $this->assertDatabaseCount('bookings', 5);
            $this->getJson('/api/v1/connected-accounts')->assertOk()
                ->assertJsonPath('data.0.latest_history_sync.status', 'success')
                ->assertJsonPath('data.0.latest_history_sync.messages_seen', 2)
                ->assertJsonPath('data.0.latest_history_sync.messages_checked', 2)
                ->assertJsonPath('data.0.latest_history_sync.completed_at', now()->toIso8601String());

            $this->postJson("$base/sync-history", $range)->assertAccepted();
            $this->assertDatabaseCount('bookings', 5);
            $this->assertSame($cursor, $account->cursor('sandbox_seen')->cursor_value);

            $this->travel(1)->minute();
            $this->postJson("$base/sync-history", [...$range, 'end_date' => '2026-11-14'])
                ->assertUnprocessable()->assertJsonPath('error.code', 'VALIDATION_ERROR');
            $this->postJson("$base/pause")->assertOk();
            $this->postJson("$base/sync-history", $range)->assertConflict();
        } finally {
            File::deleteDirectory($inbox);
        }
    }

    public function test_a_new_sandbox_booking_is_visible_only_to_its_owner(): void
    {
        $inbox = sys_get_temp_dir().'/booking-flow-'.Str::uuid();
        config([
            'integrations.sandbox' => true,
            'integrations.sandbox_inbox_path' => $inbox,
            'booking.ai.provider' => 'heuristic',
            'services.google.client_id' => null,
        ]);
        $this->freezeTime();

        try {
            $this->getJson('/api/v1/bookings')->assertUnauthorized();
            $registration = $this->postJson('/api/v1/auth/register', [
                'name' => 'Asha Rao', 'email' => 'asha@example.test', 'password' => 'test-password',
                'password_confirmation' => 'test-password', 'device_name' => 'Feature test',
            ])->assertCreated();
            $token = $registration->json('data.token');

            $connection = $this->withToken($token)->postJson('/api/v1/connected-accounts/gmail/connect')->assertOk();
            $account = ConnectedAccount::query()->sole();
            $this->assertNotNull($account->cursor_established_at);
            $this->get($connection->json('data.authorization_url'))->assertRedirectContains('status=success');
            $this->getJson('/api/v1/bookings')->assertJsonCount(0, 'data');

            $today = now()->toISOString();
            $future = now()->addDays(5)->toIso8601String();
            $message = [
                'from' => 'Example Airlines <tickets@example.test>',
                'subject' => 'Flight booking confirmed',
                'text' => "Booking reference: NEW123\nAirline: Example Airlines\nDeparture: {$future}\nOrigin: Delhi\nDestination: Mumbai",
                'received_at' => $today,
            ];
            File::put("{$inbox}/{$account->id}/new.json", json_encode($message));
            File::put("{$inbox}/{$account->id}/historical.json", json_encode(array_replace($message, ['received_at' => now()->subDay()->toISOString()])));
            File::put("{$inbox}/{$account->id}/forwarded.json", json_encode(array_replace($message, [
                'subject' => 'Fwd: Flight booking confirmed',
                'text' => "---------- Forwarded message ----------\nDate: ".now()->subDays(2)->toIso8601String()."\n\n".$message['text'],
            ])));
            File::put("{$inbox}/{$account->id}/old-booking-date.json", json_encode(array_replace($message, [
                'text' => str_replace('NEW123', 'OLD123', $message['text'])."\nBooked on: ".now()->subDays(2)->toDateString(),
            ])));

            $this->postJson("/api/v1/connected-accounts/{$account->id}/sync")->assertAccepted();
            $this->postJson("/api/v1/connected-accounts/{$account->id}/sync")->assertAccepted();
            $listing = $this->getJson('/api/v1/bookings/upcoming')->assertOk()->assertJsonCount(1, 'data')
                ->assertJsonPath('data.0.booking_reference', 'NEW123')->assertJsonPath('data.0.booking_status', 'confirmed');
            $this->assertDatabaseHas('source_messages', ['external_message_id' => 'historical', 'ignore_reason' => 'before_connection']);
            $this->assertDatabaseHas('source_messages', ['external_message_id' => 'forwarded', 'ignore_reason' => 'forwarded_before_connection']);
            $id = $listing->json('data.0.id');
            $this->getJson("/api/v1/bookings/{$id}")->assertOk()->assertJsonPath('data.sources.0.source_type', 'gmail');
            $this->getJson('/api/v1/bookings/summary')->assertOk()->assertJsonPath('data.upcoming', 1)
                ->assertJsonPath('data.recent_updates.0.booking_id', $id)
                ->assertJsonPath('data.recent_updates.0.to_status', 'confirmed')
                ->assertJsonPath('data.recent_updates.0.category', 'travel')
                ->assertJsonStructure(['data' => ['recent_updates' => [['subcategory', 'provider', 'start_datetime', 'from_status', 'changed_at']]]]);

            $other = User::factory()->create()->createToken('Other device')->plainTextToken;
            $this->app['auth']->forgetGuards();
            $this->withToken($other)->getJson("/api/v1/bookings/{$id}")->assertNotFound();
            $this->getJson("/api/v1/connected-accounts/{$account->id}")->assertNotFound();
        } finally {
            File::deleteDirectory($inbox);
        }
    }
}
