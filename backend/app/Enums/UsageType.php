<?php

namespace App\Enums;

enum UsageType: string
{
    case Personal = 'personal';
    case Professional = 'professional';
    case Both = 'both';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
