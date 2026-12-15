<?php

namespace Tests\Feature\Integrations;

use App\Models\Event;
use App\Models\IntegrationProvider;
use App\Services\Events\EventSyncService;
use Database\Seeders\ReferenceDataSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class AllEventsSyncTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        config(['services.allevents.api_key' => 'ae_api_test', 'services.allevents.max_pages' => 3]);
        $this->seed(ReferenceDataSeeder::class);
    }

    public function test_a_city_market_imports_upcoming_allevents_events(): void
    {
        $start = now()->addDays(10)->setTime(12, 0)->utc();
        Http::fake([
            'developer.allevents.in/v1/events/list_es' => Http::sequence()
                ->push([
                    'error' => 0, 'message' => '', 'count' => 1, 'credits_used' => 1,
                    'data' => [[
                        'event_id' => '8000001234509',
                        'eventname' => 'Mumbai Food &amp; Music Festival 2026',
                        'event_url' => 'https://allevents.in/mumbai/food-music-festival/8000001234509',
                        'start_at' => $start->copy()->setTimezone('+05:30')->toIso8601String(),
                        'start_ts' => $start->timestamp,
                        'end_ts' => $start->copy()->addHours(10)->timestamp,
                        'timezone' => '+05:30',
                        'label' => 'upcoming',
                        'venue' => ['name' => 'Jio World Garden', 'city' => 'Mumbai', 'state' => 'Maharashtra', 'country' => 'India', 'latitude' => 19.06, 'longitude' => 72.86],
                        'organizer' => ['org_id' => 42, 'name' => 'City Festivals'],
                        'categories' => ['food-drinks', 'music', 'festivals'],
                        'banner_url' => 'https://cdn.allevents.in/banner.jpg',
                        'thumb_url' => 'https://cdn.allevents.in/thumb.jpg',
                        'price' => ['currency' => 'INR', 'min' => 499.0, 'max' => 1499.0, 'is_free' => false],
                        'tickets' => ['has_tickets' => true, 'ticket_url' => 'https://allevents.in/tickets/8000001234509', 'provider' => 'AllEvents'],
                        'description' => ['short' => 'Two stages of music and street food.'],
                    ]],
                ])
                ->push(['error' => 1, 'code' => 'no_events_found', 'message' => 'No events found', 'credits_used' => 0]),
        ]);

        $result = app(EventSyncService::class)->sync('allevents', ['country' => 'IN', 'city' => 'Mumbai']);

        $this->assertSame(1, $result->fetched);
        $this->assertNotSame('failed', $result->status);
        $event = Event::query()->sole();
        $this->assertSame('8000001234509', $event->external_event_id);
        $this->assertSame('Mumbai Food & Music Festival 2026', $event->title);
        $this->assertSame('IN', $event->country);
        $this->assertSame('Jio World Garden', $event->venue);
        $this->assertSame('food', $event->category?->slug);
        $this->assertSame('https://cdn.allevents.in/banner.jpg', $event->image_url);
        $this->assertSame('INR', $event->currency);
        $this->assertEquals(499, (float) $event->ticket_price);
        $this->assertSame('https://allevents.in/tickets/8000001234509', $event->registration_url);
        $this->assertTrue($event->start_datetime->equalTo($start));

        Http::assertSentCount(2);
        Http::assertSent(fn (Request $request) => $request->hasHeader('X-API-Key', 'ae_api_test')
            && $request['city'] === 'Mumbai' && $request['country'] === 'IN'
            && (int) $request['page'] === 0 && (int) $request['reqRows'] === 10);
        $this->assertSame('allevents', $event->provider->key);
    }

    public function test_country_wide_markets_spend_no_credits(): void
    {
        Http::fake();

        $result = app(EventSyncService::class)->sync('allevents', ['country' => 'US', 'city' => null]);

        $this->assertSame(0, $result->fetched);
        Http::assertNothingSent();
    }

    public function test_an_allevents_error_marks_the_sync_failed_with_its_code(): void
    {
        Http::fake(['developer.allevents.in/*' => Http::response(
            ['error' => 1, 'code' => 'credits_exhausted', 'message' => 'Out of credits', 'credits_used' => 0],
            402,
        )]);

        $result = app(EventSyncService::class)->sync('allevents', ['country' => 'IN', 'city' => 'Pune']);

        $this->assertSame('failed', $result->status);
        $this->assertStringContainsString('credits_exhausted', implode(' ', $result->errors));
        $this->assertSame('failed', IntegrationProvider::query()->where('key', 'allevents')->value('last_sync_status'));
    }

    public function test_without_a_key_the_provider_is_skipped(): void
    {
        config(['services.allevents.api_key' => null]);
        Http::fake();

        $result = app(EventSyncService::class)->sync('allevents');

        $this->assertSame('skipped', $result->status);
        Http::assertNothingSent();
    }
}
