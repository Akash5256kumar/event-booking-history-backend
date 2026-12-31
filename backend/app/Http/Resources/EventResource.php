<?php

namespace App\Http\Resources;

use App\Models\Event;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Event */
class EventResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $link = $this->bookingLinks->first();

        return [
            ...$this->resource->only(['id', 'title', 'description', 'organizer', 'timezone', 'venue', 'address', 'city', 'state', 'country', 'latitude', 'longitude', 'image_url', 'ticket_price', 'ticket_price_max', 'currency', 'registration_url']),
            'category' => $this->category?->only(['slug', 'name']),
            // Only on /events/nearby: how far the event is from the user's location.
            ...($this->resource->getAttribute('distance_km') !== null ? ['distance_km' => (float) $this->resource->getAttribute('distance_km')] : []),
            'start_datetime' => $this->start_datetime->toIso8601String(),
            'end_datetime' => $this->end_datetime?->toIso8601String(),
            'event_status' => $this->event_status->value,
            'source' => ['provider' => $this->provider?->key, 'source_url' => $this->source_url],
            'first_discovered_at' => $this->first_discovered_at?->toIso8601String(),
            'last_verified_at' => $this->last_verified_at?->toIso8601String(),
            'is_booked' => $link !== null,
            'user_booking' => $link ? [
                'booking_id' => $link->booking_id, 'booking_status' => $link->booking->booking_status->value,
                'match_type' => $link->match_type,
            ] : null,
        ];
    }
}
