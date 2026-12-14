<?php

namespace App\Integrations\Events;

use App\Contracts\EventProviderInterface;
use App\Enums\EventStatus;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Arr;

/**
 * Ticketmaster Discovery API v2 (https://developer.ticketmaster.com/products-and-docs/apis/discovery-api/v2/).
 * Coverage is strongest in US/CA/GB/IE/AU/NZ/MX and parts of Europe; India coverage is limited.
 */
class TicketmasterConnector implements EventProviderInterface
{
    /** Ticketmaster segment → our category slug. Genre overrides take precedence. */
    private const SEGMENT_MAP = [
        'music' => 'concerts',
        'sports' => 'sports',
        'arts & theatre' => 'entertainment',
        'film' => 'entertainment',
        'miscellaneous' => 'lifestyle',
    ];

    private const GENRE_MAP = [
        'comedy' => 'entertainment',
        'theatre' => 'entertainment',
        'fairs & festivals' => 'lifestyle',
        'food & drink' => 'food',
        'lecture/seminar' => 'education',
        'business' => 'business',
        'technology' => 'technology',
        'expo' => 'exhibitions',
    ];

    /** Our category slug → Ticketmaster classificationName filter. */
    private const CLASSIFICATION_FILTER = [
        'concerts' => 'music', 'music' => 'music', 'sports' => 'sports',
        'entertainment' => 'arts & theatre', 'lifestyle' => 'miscellaneous',
    ];

    private const STATUS_MAP = [
        'onsale' => EventStatus::Scheduled, 'offsale' => EventStatus::Scheduled,
        'cancelled' => EventStatus::Cancelled, 'canceled' => EventStatus::Cancelled,
        'postponed' => EventStatus::Postponed, 'rescheduled' => EventStatus::Rescheduled,
    ];

    public function key(): string
    {
        return 'ticketmaster';
    }

    public function isConfigured(): bool
    {
        return filled(config('services.ticketmaster.api_key'));
    }

    /**
     * @param  array{country?: string, city?: ?string, category?: ?string, from?: \DateTimeInterface, to?: \DateTimeInterface, size?: int, max_pages?: int}  $filters
     */
    public function fetchEvents(array $filters): array
    {
        $this->ensureConfigured();
        $size = min((int) ($filters['size'] ?? 100), 200);
        $maxPages = max(1, (int) ($filters['max_pages'] ?? 2));

        $query = array_filter([
            'apikey' => config('services.ticketmaster.api_key'),
            'countryCode' => $filters['country'] ?? null,
            'city' => $filters['city'] ?? null,
            'classificationName' => self::CLASSIFICATION_FILTER[$filters['category'] ?? ''] ?? null,
            'startDateTime' => isset($filters['from']) ? $this->tmDate($filters['from']) : null,
            'endDateTime' => isset($filters['to']) ? $this->tmDate($filters['to']) : null,
            'sort' => 'date,asc',
            'size' => $size,
        ], fn ($v) => $v !== null && $v !== '');

        $events = [];
        for ($page = 0; $page < $maxPages; $page++) {
            // Deep paging limit: size * page must stay below 1000.
            if ($size * ($page + 1) > 1000) {
                break;
            }
            $json = $this->get('/events.json', $query + ['page' => $page]);
            array_push($events, ...array_values(Arr::get($json, '_embedded.events', [])));
            $totalPages = (int) Arr::get($json, 'page.totalPages', 0);
            if ($page + 1 >= $totalPages) {
                break;
            }
        }

        return $events;
    }

    public function fetchEvent(string $externalId): array
    {
        $this->ensureConfigured();

        return $this->get('/events/'.rawurlencode($externalId).'.json', ['apikey' => config('services.ticketmaster.api_key')]);
    }

    public function normalize(array $event): array
    {
        $venue = Arr::get($event, '_embedded.venues.0', []);
        $timezone = Arr::get($event, 'dates.timezone') ?: Arr::get($venue, 'timezone');
        $price = collect(Arr::get($event, 'priceRanges', []))->first();
        $url = Arr::get($event, 'url');
        $statusCode = strtolower((string) Arr::get($event, 'dates.status.code', 'onsale'));
        $lat = Arr::get($venue, 'location.latitude');
        $lng = Arr::get($venue, 'location.longitude');

        return [
            'external_event_id' => (string) Arr::get($event, 'id', ''),
            'title' => trim((string) Arr::get($event, 'name', '')),
            'description' => Arr::get($event, 'description') ?: Arr::get($event, 'info') ?: Arr::get($event, 'pleaseNote'),
            'category_slug' => $this->category($event),
            'organizer' => Arr::get($event, 'promoter.name') ?: Arr::get($event, '_embedded.attractions.0.name'),
            'start_datetime' => $this->startDate($event, $timezone),
            'end_datetime' => ($end = Arr::get($event, 'dates.end.dateTime')) ? CarbonImmutable::parse($end)->utc() : null,
            'timezone' => $timezone,
            'venue' => Arr::get($venue, 'name'),
            'address' => Arr::get($venue, 'address.line1'),
            'city' => Arr::get($venue, 'city.name'),
            'state' => Arr::get($venue, 'state.name'),
            'country' => ($c = Arr::get($venue, 'country.countryCode')) ? strtoupper($c) : null,
            'latitude' => is_numeric($lat) ? (float) $lat : null,
            'longitude' => is_numeric($lng) ? (float) $lng : null,
            'image_url' => $this->bestImage(Arr::get($event, 'images', [])),
            'ticket_price' => isset($price['min']) ? number_format((float) $price['min'], 2, '.', '') : null,
            'ticket_price_max' => isset($price['max']) ? number_format((float) $price['max'], 2, '.', '') : null,
            'currency' => isset($price['currency']) ? strtoupper($price['currency']) : null,
            'registration_url' => $url,
            'source_url' => $url,
            'event_status' => (self::STATUS_MAP[$statusCode] ?? EventStatus::Scheduled)->value,
            'popularity_score' => 0,
        ];
    }

    private function category(array $event): ?string
    {
        $classification = collect(Arr::get($event, 'classifications', []))->firstWhere('primary', true)
            ?? Arr::get($event, 'classifications.0', []);
        $genre = strtolower((string) Arr::get($classification, 'genre.name', ''));
        $segment = strtolower((string) Arr::get($classification, 'segment.name', ''));

        return self::GENRE_MAP[$genre] ?? self::SEGMENT_MAP[$segment] ?? 'entertainment';
    }

    private function startDate(array $event, ?string $timezone): ?CarbonImmutable
    {
        if ($dt = Arr::get($event, 'dates.start.dateTime')) {
            return CarbonImmutable::parse($dt)->utc();
        }
        $date = Arr::get($event, 'dates.start.localDate');
        if (! $date || Arr::get($event, 'dates.start.dateTBD') || Arr::get($event, 'dates.start.dateTBA')) {
            return null;
        }
        $time = Arr::get($event, 'dates.start.localTime', '00:00:00');

        return CarbonImmutable::parse("{$date} {$time}", $timezone ?: 'UTC')->utc();
    }

    /** Widest 16:9 image, falling back to the widest image of any ratio. */
    private function bestImage(array $images): ?string
    {
        $images = collect($images)->filter(fn ($i) => ! empty($i['url']));
        $pick = $images->where('ratio', '16_9')->sortByDesc('width')->first()
            ?? $images->sortByDesc('width')->first();

        return $pick['url'] ?? null;
    }

    private function tmDate(\DateTimeInterface $date): string
    {
        return CarbonImmutable::instance($date)->utc()->format('Y-m-d\TH:i:s\Z');
    }

    private function get(string $path, array $query): array
    {
        try {
            $response = ProviderHttp::client(config('services.ticketmaster.base_url'))->get($path, $query);
        } catch (ConnectionException) {
            throw new EventProviderException('ticketmaster connection failed');
        }

        return ProviderHttp::json($response, 'ticketmaster');
    }

    private function ensureConfigured(): void
    {
        if (! $this->isConfigured()) {
            throw new EventProviderException('ticketmaster is not configured');
        }
    }
}
