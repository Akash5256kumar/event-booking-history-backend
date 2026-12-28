<?php

namespace App\Events\Bookings;

use App\Models\Booking;
use Illuminate\Foundation\Events\Dispatchable;

/**
 * Domain event fired by BookingUpsertService after the DB transaction commits.
 * Listeners (notifications, reminders, event matching) live in other modules.
 *
 * @param  array<string, array{old: mixed, new: mixed}>  $changes  field diffs (empty for creation)
 */
class BookingUpdated
{
    use Dispatchable;

    public function __construct(
        public readonly Booking $booking,
        public readonly array $changes = [],
        public readonly bool $needsVerification = false,
        // The person made this change in the app, so there is nothing to notify them about.
        public readonly bool $byUser = false,
    ) {}
}
