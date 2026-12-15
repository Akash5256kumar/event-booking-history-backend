<?php

namespace App\Enums;

enum BookingCategory: string
{
    case Travel = 'travel';
    case Accommodation = 'accommodation';
    case Entertainment = 'entertainment';
    case Sports = 'sports';
    case Professional = 'professional';
    case Subscription = 'subscription';
    case Other = 'other';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
