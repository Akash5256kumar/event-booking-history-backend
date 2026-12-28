<?php

namespace App\Enums;

enum SourceType: string
{
    case Gmail = 'gmail';
    case Outlook = 'outlook';
    case Zoho = 'zoho';
    case Document = 'document';
    case Manual = 'manual';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
