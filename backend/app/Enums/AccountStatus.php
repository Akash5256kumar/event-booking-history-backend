<?php

namespace App\Enums;

enum AccountStatus: string
{
    case Active = 'active';
    case Paused = 'paused';
    case ReauthRequired = 'reauth_required';
    case Error = 'error';
    case Disconnected = 'disconnected';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
