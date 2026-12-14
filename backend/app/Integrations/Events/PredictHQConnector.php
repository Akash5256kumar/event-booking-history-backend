<?php

namespace App\Integrations\Events;

use App\Contracts\EventProviderInterface;
use App\Enums\EventStatus;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Arr;

/**
 * PredictHQ Events API (https://docs.predicthq.com/api/events/search-events). Access requires an
 * approved PredictHQ plan; PredictHQ does not provide ticket/registration URLs or prices.
 */
class PredictHQConnector implements EventProviderInterface
{
    /** PredictHQ categories we ingest → our category slug. */
    public const CATEGORY_MAP = [
        'concerts' => 'concerts',
        'sports' => 'sports',
        'conferences' => 'conferences',
        'expos' => 'exhibitions',
        'performing-arts' => 'entertainment',
        'festivals' => 'lifestyle',
        'community' => 'lifestyle',
    ];

    /** Our category slug → PredictHQ categories (for an explicit category filter). */
    private const FILTER_MAP = [
        'concerts' => 'concerts', 'music' => 'concerts,festivals', 'sports' => 'sports',
        'conferences' => 'conferences', 'business' => 'conferences,expos', 'technology' => 'conferences,expos',
        'exhibitions' => 'expos', 'entertainment' => 'performing-arts', 'lifestyle' => 'festivals,community',
    ];

    private const STATE_MAP = [
        'active' => EventStatus::Scheduled, 'predicted' => EventStatus::Scheduled,
        'cancelled' => EventStatus::Cancelled, 'deleted' => EventStatus::Cancelled,
        'postponed' => EventStatus::Postponed, 'archived' => EventStatus::Completed,
    ];

    private const PAGE_LIMIT = 50;

    public function key(): string
    {
        return 'predicthq';
    }

    public function isConfigured(): bool
    {
        return filled(config('services.predicthq.access_token'));
    }

    /**
     * @param  array{country?: string, city?: ?string, latitude?: ?float, longitude?: ?float, radius_km?: int, category?: ?string, from?: \DateTimeInterface, to?: \DateTimeInterface, max_pages?: int}  $filters
     */
    public function fetchEvents(array $filters): array
    {
        $this->ensureConfigured();
        $maxPages = max(1, (int) ($filters['max_pages'] ?? 2));
        $within = isset($filters['latitude'], $filters['longitude'])
            ? sprintf('%dkm@%s,%s', $filters['radius_km'] ?? 30, $filters['latitude'], $filters['longitude'])
            : null;

        $query = array_filter([
            'country' => $filters['country'] ?? null,
            'category' => self::FILTER_MAP[$filters['category'] ?? ''] ?? implode(',', array_keys(self::CATEGORY_MAP)),
            'active.gte' => isset($filters['from']) ? CarbonImmutable::instance($filters['from'])->utc()->toDateString() : null,
            'active.lte' => isset($filters['to']) ? CarbonImmutable::instance($filters['to'])->utc()->toDateString() : null,
            'within' => $within,
            'state' => 'active,postponed,cancelled,predicted',
            'sort' => '-rank',
            'limit' => self::PAGE_LIMIT,
        ], fn ($v) => $v !== null && $v !== '');

        $events = [];
        for ($page = 0; $page < $maxPages; $page++) {
            $json = $this->get('/events/', $query + ['offset' => $page * self::PAGE_LIMIT]);
            array_push($events, ...array_values($json['results'] ?? []));
            if (empty($json['next'])) {
                break;
            }
        }

        return $events;
    }

    public function fetchEvent(string $externalId): array
    {
        $this->ensureConfigured();
        $json = $this->get('/events/', ['id' => $externalId]);

        return $json['results'][0] ?? throw new EventProviderException('predicthq event not found');
    }

    public function normalize(array $event): array
    {
        $venue = collect($event['entities'] ?? [])->firstWhere('type', 'venue') ?? [];
        $coords = Arr::get($event, 'geo.geometry.coordinates') ?? ($event['location'] ?? null);
        $hasPoint = is_array($coords) && count($coords) === 2 && Arr::get($event, 'geo.geometry.type', 'Point') === 'Point';
        $state = strtolower((string) ($event['state'] ?? 'active'));
        $country = Arr::get($event, 'geo.address.country_code') ?? ($event['country'] ?? null);

        return [
            'external_event_id' => (string) ($event['id'] ?? ''),
            'title' => trim((string) ($event['title'] ?? '')),
            'description' => filled($event['description'] ?? null) ? $event['description'] : null,
            'category_slug' => self::CATEGORY_MAP[$event['category'] ?? ''] ?? null,
            'organizer' => null,
            'start_datetime' => ! empty($event['start']) ? CarbonImmutable::parse($event['start'])->utc() : null,
            'end_datetime' => ! empty($event['end']) && ($event['end'] ?? null) !== ($event['start'] ?? null)
                ? CarbonImmutable::parse($event['end'])->utc() : null,
            'timezone' => $event['timezone'] ?? null,
            'venue' => $venue['name'] ?? null,
            'address' => $venue['formatted_address'] ?? Arr::get($event, 'geo.address.formatted_address'),
            'city' => Arr::get($event, 'geo.address.locality'),
            'state' => Arr::get($event, 'geo.address.region'),
            'country' => $country ? strtoupper($country) : null,
            'latitude' => $hasPoint ? (float) $coords[1] : null,
            'longitude' => $hasPoint ? (float) $coords[0] : null,
            'image_url' => null,
            'ticket_price' => null,
            'ticket_price_max' => null,
            'currency' => null,
            'registration_url' => null,
            'source_url' => null,
            'event_status' => (self::STATE_MAP[$state] ?? EventStatus::Scheduled)->value,
            // Expected attendance is the best popularity signal; rank (0–100) is the fallback.
            'popularity_score' => (int) ($event['phq_attendance'] ?? (($event['rank'] ?? 0) * 10)),
        ];
    }

    private function get(string $path, array $query): array
    {
        try {
            $response = ProviderHttp::client(config('services.predicthq.base_url'))
                ->withToken((string) config('services.predicthq.access_token'))
                ->get($path, $query);
        } catch (ConnectionException) {
            throw new EventProviderException('predicthq connection failed');
        }

        return ProviderHttp::json($response, 'predicthq');
    }

    private function ensureConfigured(): void
    {
        if (! $this->isConfigured()) {
            throw new EventProviderException('predicthq is not configured');
        }
    }
}
