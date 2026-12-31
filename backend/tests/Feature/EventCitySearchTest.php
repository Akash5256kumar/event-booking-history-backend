<?php

namespace Tests\Feature;

use App\Models\Event;
use App\Models\IntegrationProvider;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class EventCitySearchTest extends TestCase
{
    use RefreshDatabase;

    public function test_one_letter_suggests_matching_cities_with_prefix_matches_first(): void
    {
        $provider = IntegrationProvider::query()->create(['key' => 'manual', 'name' => 'Manual', 'type' => 'events']);
        $event = function (string $city, string $country = 'IN', string $status = 'scheduled', string $start = '+5 days') use ($provider): void {
            static $n = 0;
            Event::query()->create([
                'provider_id' => $provider->id, 'external_event_id' => 'e'.(++$n), 'title' => "Show {$n}",
                'start_datetime' => now()->modify($start), 'city' => $city, 'country' => $country,
                'event_status' => $status, 'first_discovered_at' => now(),
            ]);
        };
        $event('Delhi');
        $event('Delhi');
        $event('Dehradun');
        $event('Hyderabad');
        $event('Mumbai');
        $event('Dubai', 'AE');
        $event('Dharamshala', status: 'cancelled');
        $event('Darjeeling', start: '-2 days');

        $this->actingAs(User::factory()->create());

        $cities = $this->getJson('/api/v1/events/cities?country=IN&q=d')->assertOk()->json('data');
        $this->assertSame(['Delhi', 'Dehradun', 'Hyderabad'], array_column($cities, 'city'));
        $this->assertSame(2, $cities[0]['events_count']);

        $this->assertSame(['Mumbai'], array_column($this->getJson('/api/v1/events/cities?q=MUM')->json('data'), 'city'));
        $this->assertSame([], $this->getJson('/api/v1/events/cities?q=%25')->json('data'));
        $this->assertCount(4, $this->getJson('/api/v1/events/cities?country=IN')->json('data'));
    }

    public function test_nearby_lists_events_around_a_point_nearest_first(): void
    {
        $provider = IntegrationProvider::query()->create(['key' => 'manual', 'name' => 'Manual', 'type' => 'events']);
        $event = function (string $title, ?float $lat, ?float $lng, string $city, string $state, string $status = 'scheduled') use ($provider): void {
            Event::query()->create([
                'provider_id' => $provider->id, 'external_event_id' => $title, 'title' => $title,
                'start_datetime' => now()->addDays(3), 'city' => $city, 'state' => $state, 'country' => 'IN',
                'latitude' => $lat, 'longitude' => $lng, 'event_status' => $status, 'first_discovered_at' => now(),
            ]);
        };
        // User stands in Cyber City, Gurugram (28.495, 77.089).
        $event('Cyber Hub gig', 28.4950, 77.0890, 'Gurugram', 'Haryana');
        $event('Sector 29 comedy', 28.4670, 77.0630, 'Gurugram', 'Haryana');
        $event('Connaught Place fair', 28.6315, 77.2167, 'New Delhi', 'Delhi');
        $event('Jaipur fest', 26.9124, 75.7873, 'Jaipur', 'Rajasthan');
        $event('Venue TBA meetup', null, null, 'Gurugram', 'Haryana');
        $event('Called off', 28.4951, 77.0891, 'Gurugram', 'Haryana', 'cancelled');

        $this->actingAs(User::factory()->create());

        $nearby = $this->getJson('/api/v1/events/nearby?lat=28.495&lng=77.089&radius_km=10')->assertOk();
        $this->assertSame(['Cyber Hub gig', 'Sector 29 comedy', 'Venue TBA meetup'], array_column($nearby->json('data'), 'title'));
        $this->assertEquals(0, $nearby->json('data.0.distance_km'));
        $this->assertEqualsWithDelta(4.0, $nearby->json('data.1.distance_km'), 0.5);
        $this->assertArrayNotHasKey('distance_km', $nearby->json('data.2'));
        $this->assertSame('Gurugram', $nearby->json('meta.city'));

        $wider = $this->getJson('/api/v1/events/nearby?lat=28.495&lng=77.089')->json('data');
        $this->assertContains('Connaught Place fair', array_column($wider, 'title'));
        $this->assertNotContains('Jaipur fest', array_column($wider, 'title'));
        $this->getJson('/api/v1/events/nearby?lat=200&lng=77')->assertUnprocessable();

        $this->assertSame(['Delhi', 'Haryana', 'Rajasthan'], array_column($this->getJson('/api/v1/events/states?country=IN')->json('data'), 'state'));
        $this->assertSame(3, collect($this->getJson('/api/v1/events/states')->json('data'))->firstWhere('state', 'Haryana')['events_count']);
        $this->assertSame(['Gurugram'], array_column($this->getJson('/api/v1/events/cities?state=Haryana')->json('data'), 'city'));
    }
}
