<?php

namespace Tests\Feature\Bookings;

use App\Models\Booking;
use App\Models\SourceRecord;
use App\Models\User;
use App\Models\UserNotification;
use App\Models\UserReminder;
use App\Services\Bookings\BookingUpsertService;
use App\Services\Bookings\TravelUpdates;
use App\Services\Extraction\BookingDataValidator;
use App\Services\Extraction\ExtractionSchema;
use App\Services\Reminders\ReminderDispatcher;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class TravelUpdatesTest extends TestCase
{
    use RefreshDatabase;

    private User $user;

    protected function setUp(): void
    {
        parent::setUp();
        $this->travelTo(CarbonImmutable::parse('2026-12-20 09:00', 'Asia/Kolkata'));
        $this->user = User::factory()->create();
    }

    public function test_a_delay_email_moves_the_time_and_says_what_changed(): void
    {
        $booking = $this->flight();

        $this->email('booking_modification', [
            'start_datetime' => '2026-12-30T07:25:00+05:30',
            'change_summary' => 'Flight 6E 203 is delayed by 45 minutes.',
        ]);

        $this->assertSame('2026-12-30 01:55:00', $booking->fresh()->start_datetime->utc()->toDateTimeString());
        $notification = UserNotification::query()->where('type', 'booking_modified')->sole();
        $this->assertSame('Time changed: Delhi → Mumbai', $notification->title);
        $this->assertSame('Now Wed 30 Dec, 7:25 AM (was 6:40 AM).', $notification->body);

        $this->actingAs($this->user)->getJson('/api/v1/bookings')->assertOk()
            ->assertJsonPath('data.0.last_change.summary', 'Flight 6E 203 is delayed by 45 minutes.')
            ->assertJsonPath('data.0.last_change.fields', ['start_datetime'])
            ->assertJsonPath('data.0.live_status_url', 'https://www.google.com/search?q=6E203%20flight%20status');
    }

    public function test_a_gate_change_alone_is_saved_and_notified(): void
    {
        $booking = $this->flight();

        $this->email('booking_modification', [
            'details' => [['label' => 'Gate', 'value' => '42B'], ['label' => 'Baggage allowance', 'value' => '15 kg']],
        ]);

        $this->assertContains(['label' => 'Gate', 'value' => '42B'], $booking->fresh()->metadata['details']);
        $notification = UserNotification::query()->where('type', 'booking_modified')->sole();
        $this->assertSame('Gate updated: Delhi → Mumbai', $notification->title);
        $this->assertSame('Gate: 42B.', $notification->body);

        $this->actingAs($this->user)->getJson("/api/v1/bookings/{$booking->id}")->assertOk()
            ->assertJsonPath('data.last_change.changes.details.new', ['Gate' => '42B'])
            ->assertJsonPath('data.last_change.changes.details.old', ['Gate' => null]);

        // The same gate again is not news.
        $this->email('booking_modification', ['details' => [['label' => 'Gate', 'value' => '42b']]]);
        $this->assertSame(1, UserNotification::query()->where('type', 'booking_modified')->count());
    }

    public function test_a_cancellation_shows_as_the_last_change(): void
    {
        $booking = $this->flight();

        $this->email('booking_cancellation', ['change_summary' => 'IndiGo cancelled flight 6E 203.']);

        $this->actingAs($this->user)->getJson("/api/v1/bookings/{$booking->id}")->assertOk()
            ->assertJsonPath('data.booking_status', 'cancelled')
            ->assertJsonPath('data.last_change.fields', ['booking_status'])
            ->assertJsonPath('data.last_change.summary', 'IndiGo cancelled flight 6E 203.');
    }

    public function test_a_new_booking_has_no_last_change(): void
    {
        $booking = $this->flight();

        $this->actingAs($this->user)->getJson("/api/v1/bookings/{$booking->id}")->assertOk()
            ->assertJsonPath('data.last_change', null);
    }

    public function test_live_status_links_use_official_public_pages(): void
    {
        $updates = app(TravelUpdates::class);
        $train = fn (array $attributes) => new Booking(['subcategory' => 'train', 'title' => 'Delhi → Mumbai train', ...$attributes]);

        $this->assertSame('https://www.google.com/search?q=12952%20train%20running%20status',
            $updates->liveStatusUrl($train(['metadata' => ['details' => [['label' => 'Train', 'value' => '12952 Mumbai Rajdhani']]]])));
        $this->assertSame(TravelUpdates::IRCTC_PNR_URL, $updates->liveStatusUrl($train(['booking_reference' => '4521897365'])));
        $this->assertNull($updates->liveStatusUrl($train([])));
        $this->assertNull($updates->liveStatusUrl(new Booking(['subcategory' => 'hotel', 'title' => 'Taj 6E 203'])));

        $flight = fn (string $title, array $details = []) => $updates->flightNumber(new Booking(['subcategory' => 'flight', 'title' => $title, 'metadata' => ['details' => $details]]));
        $this->assertSame('AI101', $flight('Delhi → London', [['label' => 'Flight number', 'value' => 'AI-101']]));
        $this->assertSame('6E203', $flight('IndiGo 6E 203 to Pune'));
        $this->assertSame('UK955', $flight('Vistara UK-955 to Pune'));
        $this->assertNull($flight('Flight to Goa on 12 Jan', [['label' => 'Flight duration', 'value' => '2h 10m']]));
    }

    public function test_reminders_carry_a_travel_tip(): void
    {
        $booking = $this->flight();
        $this->travelTo($booking->start_datetime->copy()->subMinutes(170));

        app(ReminderDispatcher::class)->dispatchDue();

        $notification = UserNotification::query()->where('type', 'booking_reminder')->latest('id')->firstOrFail();
        $this->assertSame('Upcoming: Delhi → Mumbai', $notification->title);
        $this->assertStringStartsWith('Departs 2 hours', $notification->body);
        $this->assertStringContainsString('Time to head to the airport.', $notification->body);
        $this->assertTrue(UserReminder::query()->where('offset_minutes', 1440)->where('status', 'sent')->exists());
    }

    private function flight(): Booking
    {
        $this->email('flight_confirmation', [
            'title' => 'Delhi → Mumbai', 'category' => 'travel', 'subcategory' => 'flight', 'provider' => 'IndiGo',
            'booking_reference' => 'ABC123', 'start_datetime' => '2026-12-30T06:40:00+05:30', 'timezone' => 'Asia/Kolkata',
            'location' => 'Delhi', 'destination' => 'Mumbai',
            'details' => [['label' => 'Flight number', 'value' => '6E 203'], ['label' => 'Departure terminal', 'value' => 'T1']],
        ]);

        return Booking::query()->sole();
    }

    private function email(string $classification, array $booking): void
    {
        $source = SourceRecord::query()->create([
            'user_id' => $this->user->id, 'source_type' => 'gmail', 'source_timestamp' => now(), 'status' => 'processed',
        ]);
        $data = [...ExtractionSchema::emptyBooking(), 'provider' => 'IndiGo', 'booking_reference' => 'ABC123', ...$booking];

        $clean = app(BookingDataValidator::class)->validate($data);

        app(BookingUpsertService::class)->upsertFromExtraction($source, null, $clean['data'], $classification, 0.95, true);
    }
}
