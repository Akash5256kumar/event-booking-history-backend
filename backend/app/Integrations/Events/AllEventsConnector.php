<?php

namespace App\Integrations\Events;

use App\Contracts\EventProviderInterface;
use App\Enums\EventStatus;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Arr;

/**
 * AllEvents developer API (https://developer.allevents.in/docs). Lists a city's upcoming events with
 * `events/list_es` and reads one event with `get_event`. Every call that returns data costs credits,
 * and pages hold at most 10 events, so each market is limited to a few pages.
 */
class AllEventsConnector implements EventProviderInterface
{
    /** AllEvents category slugs → our category slug. The first match on an event wins. */
    public const CATEGORY_MAP = [
        'concerts' => 'concerts', 'music' => 'music', 'jazz' => 'music', 'dj' => 'music',
        'sports' => 'sports', 'running' => 'sports', 'fitness' => 'sports', 'outdoor' => 'sports',
        'business' => 'business', 'networking' => 'business', 'startups' => 'business', 'meetups' => 'business',
        'technology' => 'technology', 'tech' => 'technology', 'gaming' => 'technology',
        'conferences' => 'conferences', 'workshops' => 'workshops', 'classes' => 'education', 'education' => 'education',
        'exhibitions' => 'exhibitions', 'art' => 'exhibitions', 'comedy' => 'entertainment',
        'theatre' => 'entertainment', 'nightlife' => 'entertainment', 'parties' => 'entertainment',
        'festivals' => 'lifestyle', 'markets' => 'lifestyle', 'wellness' => 'lifestyle', 'food-drinks' => 'food',
    ];

    /** Our category slug → AllEvents `category` filter. */
    private const FILTER_MAP = [
        'concerts' => 'music', 'music' => 'music', 'sports' => 'sports', 'business' => 'business,meetups',
        'technology' => 'technology', 'conferences' => 'conferences', 'workshops' => 'workshops',
        'exhibitions' => 'art', 'entertainment' => 'comedy,nightlife', 'lifestyle' => 'festivals,markets',
        'food' => 'food-drinks', 'education' => 'classes',
    ];

    /** Soft, free answers that just mean "no more events here". */
    private const EMPTY_CODES = ['no_events_found', 'end_of_results'];

    private const PAGE_SIZE = 10;

    public function key(): string
    {
        return 'allevents';
    }

    public function isConfigured(): bool
    {
        return filled(config('services.allevents.api_key'));
    }

    /**
     * AllEvents lists events per city, so a country-wide market (no city) is skipped.
     *
     * @param  array{country?: string, city?: ?string, category?: ?string, from?: \DateTimeInterface, to?: \DateTimeInterface, max_pages?: int}  $filters
     */
    public function fetchEvents(array $filters): array
    {
        $this->ensureConfigured();
        $city = trim((string) ($filters['city'] ?? ''));
        if ($city === '') {
            return [];
        }
        $country = strtoupper((string) ($filters['country'] ?? 'IN'));
        $maxPages = max(1, (int) ($filters['max_pages'] ?? config('services.allevents.max_pages', 2)));

        $query = array_filter([
            'city' => $city,
            'country' => $country,
            'sdate' => isset($filters['from']) ? CarbonImmutable::instance($filters['from'])->toDateString() : null,
            'edate' => isset($filters['to']) ? CarbonImmutable::instance($filters['to'])->toDateString() : null,
            'category' => self::FILTER_MAP[$filters['category'] ?? ''] ?? null,
            'sort' => 'popular',
            'reqRows' => self::PAGE_SIZE,
            'shortDesc' => 1,
        ], fn ($value) => $value !== null && $value !== '');

        $events = [];
        for ($page = 0; $page < $maxPages; $page++) {
            $json = $this->call('/events/list_es', $query + ['page' => $page]);
            $rows = array_values(array_filter((array) ($json['data'] ?? []), 'is_array'));
            if ($rows === []) {
                break;
            }
            foreach ($rows as $row) {
                // Results come most popular first; keep that order as a popularity signal, and
                // remember the market country because venue.country may be a full name.
                $row['_rank'] = count($events);
                $row['_market_country'] = $country;
                $events[] = $row;
            }
        }

        return $events;
    }

    public function fetchEvent(string $externalId): array
    {
        $this->ensureConfigured();
        $json = $this->call('/get_event', ['event_id' => $externalId]);

        return is_array($json['data'] ?? null) ? $json['data'] : throw new EventProviderException('allevents event not found');
    }

    public function normalize(array $event): array
    {
        $start = $this->moment($event['start_ts'] ?? null, $event['start_at'] ?? null);
        $end = $this->moment($event['end_ts'] ?? null, $event['end_at'] ?? null);
        $price = (array) ($event['price'] ?? []);
        $free = ($price['is_free'] ?? false) === true;
        $url = filled($event['event_url'] ?? null) ? (string) $event['event_url'] : null;
        $lat = Arr::get($event, 'venue.latitude');
        $lng = Arr::get($event, 'venue.longitude');
        $venueCountry = (string) Arr::get($event, 'venue.country', '');

        return [
            'external_event_id' => (string) ($event['event_id'] ?? ''),
            'title' => trim(html_entity_decode((string) ($event['eventname'] ?? ''), ENT_QUOTES)),
            'description' => Arr::get($event, 'description.text') ?: Arr::get($event, 'description.short'),
            'category_slug' => $this->category((array) ($event['categories'] ?? [])),
            'organizer' => Arr::get($event, 'organizer.name'),
            'start_datetime' => $start,
            'end_datetime' => $end && $start && $end->gt($start) ? $end : null,
            'timezone' => filled($event['timezone'] ?? null) ? (string) $event['timezone'] : null,
            'venue' => Arr::get($event, 'venue.name'),
            'address' => Arr::get($event, 'venue.full_address') ?: Arr::get($event, 'venue.street'),
            'city' => Arr::get($event, 'venue.city'),
            'state' => Arr::get($event, 'venue.state'),
            'country' => strlen($venueCountry) === 2 ? strtoupper($venueCountry) : ($event['_market_country'] ?? null),
            'latitude' => is_numeric($lat) && (float) $lat !== 0.0 ? (float) $lat : null,
            'longitude' => is_numeric($lng) && (float) $lng !== 0.0 ? (float) $lng : null,
            'image_url' => Arr::get($event, 'banner_url') ?: Arr::get($event, 'thumb_url'),
            'ticket_price' => $free ? '0.00' : $this->money($price['min'] ?? null),
            'ticket_price_max' => $free ? null : $this->money($price['max'] ?? null),
            'currency' => filled($price['currency'] ?? null) ? strtoupper((string) $price['currency']) : null,
            'registration_url' => Arr::get($event, 'tickets.ticket_url') ?: $url,
            'source_url' => $url,
            'event_status' => EventStatus::Scheduled->value,
            // AllEvents has no popularity number; earlier results in a `popular` listing rank higher.
            'popularity_score' => isset($event['_rank']) ? max(0, 1000 - (int) $event['_rank'] * 10) : 0,
        ];
    }

    /** @param  list<mixed>  $categories */
    private function category(array $categories): ?string
    {
        foreach ($categories as $slug) {
            if (is_string($slug) && isset(self::CATEGORY_MAP[strtolower($slug)])) {
                return self::CATEGORY_MAP[strtolower($slug)];
            }
        }

        return null;
    }

    private function moment(mixed $timestamp, mixed $iso): ?CarbonImmutable
    {
        if (is_numeric($timestamp) && (int) $timestamp > 0) {
            return CarbonImmutable::createFromTimestampUTC((int) $timestamp);
        }

        return filled($iso) ? CarbonImmutable::parse((string) $iso)->utc() : null;
    }

    private function money(mixed $value): ?string
    {
        return is_numeric($value) ? number_format((float) $value, 2, '.', '') : null;
    }

    /** @return array<string, mixed> */
    private function call(string $path, array $params): array
    {
        try {
            $response = ProviderHttp::client((string) config('services.allevents.base_url'))
                ->withHeaders(['X-API-Key' => (string) config('services.allevents.api_key')])
                ->asForm()
                ->post(ltrim($path, '/'), $params);
        } catch (ConnectionException) {
            throw new EventProviderException('allevents connection failed');
        }

        $json = $response->json();
        $code = is_array($json) ? (string) ($json['code'] ?? '') : '';
        if (in_array($code, self::EMPTY_CODES, true)) {
            return ['data' => []];
        }
        if ($response->failed() || ! is_array($json) || (int) ($json['error'] ?? 0) !== 0) {
            $reason = $code !== '' ? $code : 'HTTP '.$response->status();

            throw new EventProviderException("allevents request failed ({$reason})");
        }

        return $json;
    }

    private function ensureConfigured(): void
    {
        if (! $this->isConfigured()) {
            throw new EventProviderException('allevents is not configured');
        }
    }
}
