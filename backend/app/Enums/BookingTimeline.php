<?php

namespace App\Enums;

enum BookingTimeline: string
{
    case Upcoming = 'upcoming';
    case Live = 'live';
    case Past = 'past';
    case Cancelled = 'cancelled';
    case Unscheduled = 'unscheduled';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
