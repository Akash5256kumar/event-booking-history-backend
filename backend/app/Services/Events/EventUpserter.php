<?php

namespace App\Services\Events;

use App\Enums\EventStatus;
use App\Models\Event;
use App\Models\EventCategory;
use App\Models\EventSource;
use App\Models\IntegrationProvider;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;

/**
 * Writes one normalised provider event. Idempotent on (provider, external_event_id); a sighting
 * of an event already listed by another provider (same dedupe hash) is linked as an extra
 * event_source instead of creating a duplicate event.
 */
class EventUpserter
{
    /** Columns a provider may write. Secondary providers only fill columns that are still empty. */
    private const FIELDS = [
        'title', 'description', 'organizer', 'start_datetime', 'end_datetime', 'timezone', 'venue', 'address',
        'city', 'state', 'country', 'latitude', 'longitude', 'image_url', 'ticket_price', 'ticket_price_max',
        'currency', 'registration_url', 'source_url', 'popularity_score',
    ];

    private const FILLABLE_FROM_SECONDARY = [
        'description', 'organizer', 'end_datetime', 'venue', 'address', 'state', 'latitude', 'longitude',
        'image_url', 'ticket_price', 'ticket_price_max', 'currency', 'registration_url',
    ];

    /** @var array<string, int|null> */
    private array $categoryIds = [];

    public function upsert(IntegrationProvider $provider, array $n): EventUpsertResult
    {
        if (blank($n['external_event_id'] ?? null) || blank($n['title'] ?? null) || empty($n['start_datetime'])) {
            return new EventUpsertResult(EventUpsertResult::SKIPPED);
        }
        $n['title'] = mb_substr($n['title'], 0, 255);

        return DB::transaction(function () use ($provider, $n) {
            $now = now();
            $source = EventSource::query()
                ->where('integration_provider_id', $provider->id)
                ->where('external_event_id', $n['external_event_id'])
                ->first();
            $event = Event::withTrashed()->where('provider_id', $provider->id)->where('external_event_id', $n['external_event_id'])->first()
                ?? ($source ? Event::withTrashed()->find($source->event_id) : null);

            if ($event?->trashed()) {
                // Removed by an admin: never resurrect from a provider feed.
                return new EventUpsertResult(EventUpsertResult::SKIPPED, $event);
            }

            $hash = TextMatch::dedupeHash($n['title'], $n['start_datetime'], $n['timezone'] ?? null, $n['city'] ?? null);

            if ($event === null) {
                $duplicate = Event::query()->where('dedupe_hash', $hash)->where('provider_id', '!=', $provider->id)->first();
                if ($duplicate) {
                    $this->fillMissing($duplicate, $n);
                    $duplicate->last_verified_at = $now;
                    $duplicate->save();
                    $this->recordSource($duplicate, $provider, $n, $now);

                    return new EventUpsertResult(EventUpsertResult::LINKED, $duplicate);
                }

                $event = Event::query()->create([
                    ...$this->attributes($n),
                    'provider_id' => $provider->id,
                    'external_event_id' => $n['external_event_id'],
                    'event_category_id' => $this->categoryId($n['category_slug'] ?? null),
                    'event_status' => $n['event_status'] ?? EventStatus::Scheduled->value,
                    'dedupe_hash' => $hash,
                    'first_discovered_at' => $now,
                    'last_verified_at' => $now,
                ]);
                $this->recordSource($event, $provider, $n, $now);

                return new EventUpsertResult(EventUpsertResult::CREATED, $event);
            }

            if ($event->provider_id !== $provider->id) {
                // Secondary sighting of an already-linked event.
                $this->fillMissing($event, $n);
                $event->last_verified_at = $now;
                $event->save();
                $this->recordSource($event, $provider, $n, $now);

                return new EventUpsertResult(EventUpsertResult::LINKED, $event);
            }

            $previousStatus = $event->event_status?->value;
            $previousStart = $event->start_datetime?->toImmutable();

            $event->fill($this->attributes($n));
            $event->dedupe_hash = $hash;
            $event->last_verified_at = $now;
            if (($n['category_slug'] ?? null) && ($categoryId = $this->categoryId($n['category_slug']))) {
                $event->event_category_id = $categoryId;
            }

            $newStatus = $n['event_status'] ?? EventStatus::Scheduled->value;
            $startMoved = $previousStart && abs($previousStart->diffInSeconds($n['start_datetime'], true)) > 60;
            if ($startMoved && $newStatus === EventStatus::Scheduled->value) {
                $newStatus = EventStatus::Rescheduled->value;
            }
            // An expired event stays completed when a feed still lists it as on sale.
            if (! ($previousStatus === EventStatus::Completed->value && $newStatus === EventStatus::Scheduled->value)) {
                $event->event_status = $newStatus;
            }
            $statusChanged = $event->event_status->value !== $previousStatus;
            $event->save();
            $this->recordSource($event, $provider, $n, $now);

            $significant = $startMoved || ($statusChanged && in_array($event->event_status, [
                EventStatus::Postponed, EventStatus::Cancelled, EventStatus::Rescheduled, EventStatus::Scheduled,
            ], true));

            return new EventUpsertResult(EventUpsertResult::UPDATED, $event, $significant, $previousStatus, $previousStart);
        });
    }

    private function attributes(array $n): array
    {
        $attrs = array_intersect_key($n, array_flip(self::FIELDS));
        foreach (['start_datetime', 'end_datetime'] as $k) {
            if (isset($attrs[$k]) && ! $attrs[$k] instanceof \DateTimeInterface) {
                $attrs[$k] = CarbonImmutable::parse($attrs[$k])->utc();
            }
        }
        $attrs['popularity_score'] = max(0, (int) ($attrs['popularity_score'] ?? 0));

        return $attrs;
    }

    private function fillMissing(Event $event, array $n): void
    {
        foreach (self::FILLABLE_FROM_SECONDARY as $field) {
            if ($event->{$field} === null && ($n[$field] ?? null) !== null) {
                $event->{$field} = $n[$field];
            }
        }
        if (($n['popularity_score'] ?? 0) > $event->popularity_score) {
            $event->popularity_score = (int) $n['popularity_score'];
        }
        if ($event->event_category_id === null && ($n['category_slug'] ?? null)) {
            $event->event_category_id = $this->categoryId($n['category_slug']);
        }
    }

    private function recordSource(Event $event, IntegrationProvider $provider, array $n, $now): void
    {
        EventSource::query()->updateOrCreate(
            ['integration_provider_id' => $provider->id, 'external_event_id' => $n['external_event_id']],
            ['event_id' => $event->id, 'source_url' => $n['source_url'] ?? null, 'last_seen_at' => $now],
        );
    }

    private function categoryId(?string $slug): ?int
    {
        if ($slug === null) {
            return null;
        }

        return $this->categoryIds[$slug] ??= EventCategory::query()->where('slug', $slug)->value('id');
    }
}
