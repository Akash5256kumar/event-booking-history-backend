<?php

namespace Tests\Feature;

use App\Jobs\Notifications\HandleBookingLifecycle;
use App\Jobs\Processing\ProcessSourceRecord;
use App\Models\Booking;
use App\Models\User;
use App\Services\Bookings\ManualBookingService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ManualBookingTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Queue::fake();
    }

    public function test_a_booking_can_be_added_with_every_field_left_empty(): void
    {
        $user = User::factory()->create();

        $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/bookings', [])
            ->assertCreated()
            ->assertJsonPath('data.title', 'Booking')
            ->assertJsonPath('data.category', 'other')
            ->assertJsonPath('data.booking_status', 'confirmed')
            ->assertJsonPath('data.needs_verification', false)
            ->assertJsonPath('data.sources.0.source_type', 'manual');

        Queue::assertPushed(HandleBookingLifecycle::class, fn (HandleBookingLifecycle $job) => $job->kind === 'created' && $job->silent);
    }

    public function test_an_event_is_saved_with_the_details_entered(): void
    {
        $user = User::factory()->create();

        $response = $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/bookings', [
                'category' => 'entertainment',
                'provider' => 'PVR Cinemas',
                'booking_reference' => ' AB-12 ',
                'start_datetime' => '2027-01-10T18:30:00+05:30',
                'end_datetime' => '2027-01-10T21:00:00+05:30',
                'venue' => 'PVR Select City',
                'price' => '450.5',
                'currency' => 'inr',
                'payment_status' => 'paid',
                'notes' => 'Seats J11, J12',
            ])
            ->assertCreated()
            ->assertJsonPath('data.title', 'PVR Cinemas')
            ->assertJsonPath('data.booking_reference', 'AB-12')
            ->assertJsonPath('data.start_datetime', '2027-01-10T13:00:00+00:00')
            ->assertJsonPath('data.currency', 'INR')
            ->assertJsonPath('data.price', '450.50')
            ->assertJsonPath('data.notes', 'Seats J11, J12');

        $booking = Booking::query()->findOrFail($response->json('data.id'));
        $this->assertSame('pvrcinemas', $booking->provider_key);
        $this->assertSame('ab12', $booking->reference_key);
    }

    public function test_invalid_values_are_rejected(): void
    {
        $user = User::factory()->create();

        $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/bookings', [
                'category' => 'party',
                'start_datetime' => '2027-01-10T18:00:00Z',
                'end_datetime' => '2027-01-09T18:00:00Z',
                'price' => -5,
            ])
            ->assertUnprocessable()
            ->assertJsonValidationErrors(['category', 'end_datetime', 'price'], 'error.details');
    }

    public function test_editing_a_detected_booking_changes_only_sent_fields_and_confirms_it(): void
    {
        $user = User::factory()->create();
        $booking = $this->detectedBooking($user);

        $this->withToken($user->createToken('Owner')->plainTextToken)
            ->patchJson("/api/v1/bookings/{$booking->id}", [
                'booking_reference' => 'NEWPNR',
                'venue' => '',
                'start_datetime' => '2027-02-01T10:00:00Z',
            ])
            ->assertOk()
            ->assertJsonPath('data.booking_reference', 'NEWPNR')
            ->assertJsonPath('data.venue', null)
            ->assertJsonPath('data.provider', 'IndiGo')
            ->assertJsonPath('data.title', 'Flight to Goa')
            ->assertJsonPath('data.booking_status', 'confirmed')
            ->assertJsonPath('data.needs_verification', false)
            ->assertJsonPath('data.status_history.0.reason', 'Edited by user');

        $booking->refresh();
        $this->assertSame('newpnr', $booking->reference_key);
        Queue::assertPushed(HandleBookingLifecycle::class, fn (HandleBookingLifecycle $job) => $job->kind === 'updated' && $job->silent);
    }

    public function test_deleting_a_booking_keeps_it_for_matching_later_emails(): void
    {
        $user = User::factory()->create();
        $booking = $this->detectedBooking($user);
        $token = $user->createToken('Owner')->plainTextToken;

        $this->withToken($token)->deleteJson("/api/v1/bookings/{$booking->id}")->assertOk();

        $this->assertSoftDeleted($booking);
        $this->withToken($token)->getJson("/api/v1/bookings/{$booking->id}")->assertNotFound();
    }

    public function test_people_cannot_edit_or_delete_someone_elses_booking(): void
    {
        $owner = User::factory()->create();
        $booking = $this->detectedBooking($owner);
        $token = User::factory()->create()->createToken('Other')->plainTextToken;

        $this->withToken($token)->patchJson("/api/v1/bookings/{$booking->id}", ['title' => 'Mine'])->assertNotFound();
        $this->withToken($token)->deleteJson("/api/v1/bookings/{$booking->id}")->assertNotFound();
        $this->assertSame('Flight to Goa', $booking->refresh()->title);
        $this->assertNotSoftDeleted($booking);
    }

    public function test_a_document_can_be_attached_without_being_read_by_the_ai(): void
    {
        Storage::fake('local_private');
        config(['booking.documents.disk' => 'local_private']);
        $user = User::factory()->create();
        $booking = $this->detectedBooking($user);
        $token = $user->createToken('Owner')->plainTextToken;

        $this->withToken($token)->post('/api/v1/documents/upload', [
            'file' => UploadedFile::fake()->create('ticket.pdf', 20, 'application/pdf'),
            'booking_id' => $booking->id,
            'extract' => '0',
        ], ['Accept' => 'application/json'])->assertCreated()->assertJsonPath('data.processing_status', 'processed');

        $this->assertSame(1, $booking->documents()->count());
        $this->assertDatabaseMissing('source_records', ['source_type' => 'document']);
        Queue::assertNotPushed(ProcessSourceRecord::class);

        $this->withToken($token)->post('/api/v1/documents/upload', [
            'file' => UploadedFile::fake()->create('ticket.pdf', 20, 'application/pdf'),
            'extract' => '0',
        ], ['Accept' => 'application/json'])->assertUnprocessable();
    }

    public function test_the_same_file_cannot_be_uploaded_twice(): void
    {
        Storage::fake('local_private');
        config(['booking.documents.disk' => 'local_private']);
        Queue::fake();
        $user = User::factory()->create();
        $booking = $this->detectedBooking($user);
        $token = $user->createToken('Owner')->plainTextToken;
        $ticket = fn (string $content = 'PNR ABC123') => UploadedFile::fake()->createWithContent('IMG-20261228-WA0001.jpg', $content);

        $this->withToken($token)->post('/api/v1/documents/upload', ['file' => $ticket()], ['Accept' => 'application/json'])->assertCreated();
        $this->withToken($token)->post('/api/v1/documents/upload', ['file' => $ticket()], ['Accept' => 'application/json'])
            ->assertStatus(409)->assertJsonPath('error.code', 'DUPLICATE_DOCUMENT');
        // A different file with the same name is fine.
        $this->withToken($token)->post('/api/v1/documents/upload', ['file' => $ticket('PNR XYZ789')], ['Accept' => 'application/json'])->assertCreated();

        // Attaching to a booking only checks that booking.
        $attach = fn () => $this->withToken($token)->post('/api/v1/documents/upload', [
            'file' => $ticket(), 'booking_id' => $booking->id, 'extract' => '0',
        ], ['Accept' => 'application/json']);
        $attach()->assertCreated();
        $attach()->assertStatus(409)->assertJsonPath('message', 'This file is already attached to this booking.');

        $this->assertSame(3, $user->documents()->count());
        Queue::assertPushed(ProcessSourceRecord::class, 2);
    }

    private function detectedBooking(User $user): Booking
    {
        $booking = app(ManualBookingService::class)->create($user, [
            'title' => 'Flight to Goa', 'category' => 'travel', 'provider' => 'IndiGo', 'booking_reference' => 'OLDPNR', 'venue' => 'T2',
        ]);
        $booking->forceFill(['booking_status' => 'pending_verification', 'needs_verification' => true])->save();
        Queue::fake();

        return $booking->refresh();
    }
}
