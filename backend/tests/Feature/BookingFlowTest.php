<?php

namespace Tests\Feature;

use App\Models\ConnectedAccount;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Str;
use Tests\TestCase;

class BookingFlowTest extends TestCase
{
    use RefreshDatabase;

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
            $this->getJson('/api/v1/bookings/summary')->assertOk()->assertJsonPath('data.upcoming', 1);

            $other = User::factory()->create()->createToken('Other device')->plainTextToken;
            $this->app['auth']->forgetGuards();
            $this->withToken($other)->getJson("/api/v1/bookings/{$id}")->assertNotFound();
            $this->getJson("/api/v1/connected-accounts/{$account->id}")->assertNotFound();
        } finally {
            File::deleteDirectory($inbox);
        }
    }
}
