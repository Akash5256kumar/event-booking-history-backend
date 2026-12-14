<?php

namespace App\Enums;

enum DocumentType: string
{
    case Ticket = 'ticket';
    case Itinerary = 'itinerary';
    case HotelVoucher = 'hotel_voucher';
    case Invoice = 'invoice';
    case Screenshot = 'screenshot';
    case Other = 'other';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
