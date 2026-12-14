<?php

namespace App\Integrations\Events;

use App\Contracts\EventProviderInterface;
use App\Models\Event;
use App\Models\IntegrationProvider;
use Carbon\CarbonImmutable;

/**
 * Admin / organizer / CSV-imported events. The database is the source of truth, so "fetching"
 * re-reads stored manual events; sync only refreshes verification timestamps and expiry.
 */
class ManualEventProvider implements EventProviderInterface
{
    public function key(): string
    {
        return 'manual';
    }

    public function isConfigured(): bool
    {
        return true;
    }

    public function fetchEvents(array $filters): array
    {
        $providerId = IntegrationProvider::query()->where('key', 'manual')->value('id');
        if ($providerId === null) {
            return [];
        }

        return Event::query()
            ->with('category:id,slug')
            ->where('provider_id', $providerId)
            ->where(fn ($q) => $q->where('start_datetime', '>=', $filters['from'] ?? now())
                ->orWhere('end_datetime', '>=', $filters['from'] ?? now()))
            ->when($filters['country'] ?? null, fn ($q, $c) => $q->where('country', $c))
            ->when($filters['city'] ?? null, fn ($q, $c) => $q->where('city', $c))
            ->get()
            ->map(fn (Event $e) => [...$e->attributesToArray(), 'category_slug' => $e->category?->slug])
            ->all();
    }

    public function fetchEvent(string $externalId): array
    {
        $providerId = IntegrationProvider::query()->where('key', 'manual')->value('id');
        $event = Event::query()->with('category:id,slug')
            ->where('provider_id', $providerId)->where('external_event_id', $externalId)->first()
            ?? throw new EventProviderException('manual event not found');

        return [...$event->attributesToArray(), 'category_slug' => $event->category?->slug];
    }

    public function normalize(array $event): array
    {
        $date = fn ($v) => $v ? CarbonImmutable::parse($v)->utc() : null;
        $status = $event['event_status'] ?? 'scheduled';

        return [
            'external_event_id' => (string) $event['external_event_id'],
            'title' => (string) $event['title'],
            'description' => $event['description'] ?? null,
            'category_slug' => $event['category_slug'] ?? null,
            'organizer' => $event['organizer'] ?? null,
            'start_datetime' => $date($event['start_datetime'] ?? null),
            'end_datetime' => $date($event['end_datetime'] ?? null),
            'timezone' => $event['timezone'] ?? null,
            'venue' => $event['venue'] ?? null,
            'address' => $event['address'] ?? null,
            'city' => $event['city'] ?? null,
            'state' => $event['state'] ?? null,
            'country' => isset($event['country']) ? strtoupper($event['country']) : null,
            'latitude' => $event['latitude'] ?? null,
            'longitude' => $event['longitude'] ?? null,
            'image_url' => $event['image_url'] ?? null,
            'ticket_price' => $event['ticket_price'] ?? null,
            'ticket_price_max' => $event['ticket_price_max'] ?? null,
            'currency' => $event['currency'] ?? null,
            'registration_url' => $event['registration_url'] ?? null,
            'source_url' => $event['source_url'] ?? null,
            'event_status' => $status instanceof \BackedEnum ? $status->value : $status,
            'popularity_score' => (int) ($event['popularity_score'] ?? 0),
        ];
    }
}
