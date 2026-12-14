<?php

namespace App\Services\Bookings;

use App\Models\Booking;

/** Outcome of BookingUpsertService::upsertFromExtraction(). */
final class UpsertResult
{
    public const CREATED = 'created';

    public const UPDATED = 'updated';

    public const CANCELLED = 'cancelled';

    public const DUPLICATE = 'duplicate';

    public const PENDING_CHANGE = 'pending_change';

    public const DISMISSED = 'dismissed';

    public const UNMATCHED = 'unmatched';

    public function __construct(
        public readonly string $action,
        public readonly ?Booking $booking = null,
        public readonly array $changes = [],
    ) {}

    public function hasBooking(): bool
    {
        return $this->booking !== null;
    }
}
