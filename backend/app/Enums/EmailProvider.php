<?php

namespace App\Enums;

enum EmailProvider: string
{
    case Gmail = 'gmail';
    case Outlook = 'outlook';
    case Zoho = 'zoho';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
