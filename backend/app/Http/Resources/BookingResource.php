<?php

namespace App\Http\Resources;

use App\Models\Booking;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin Booking */
class BookingResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'title' => $this->title,
            'category' => $this->category->value,
            'subcategory' => $this->subcategory,
            'provider' => $this->provider,
            'booking_reference' => $this->booking_reference,
            'booking_date' => $this->booking_date?->toDateString(),
            'start_datetime' => $this->start_datetime?->toIso8601String(),
            'end_datetime' => $this->end_datetime?->toIso8601String(),
            'timezone' => $this->timezone,
            'location' => $this->location,
            'destination' => $this->destination,
            'venue' => $this->venue,
            'address' => $this->address,
            'price' => $this->price,
            'currency' => $this->currency,
            'payment_status' => $this->payment_status->value,
            'booking_status' => $this->booking_status->value,
            'timeline' => $this->timeline->value,
            'needs_verification' => $this->needs_verification,
            'confidence_score' => $this->confidence_score,
            'ticket_url' => $this->ticket_url,
            'provider_url' => $this->provider_url,
            'documents_count' => $this->documents_count,
            'sources_count' => $this->sources_count,
            'linked_event_id' => $this->eventLinks->first()?->event_id,
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
