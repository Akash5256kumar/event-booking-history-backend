<?php

namespace App\Integrations\Email\Support;

final class Base64Url
{
    public static function decode(string $data): string
    {
        $decoded = base64_decode(strtr($data, '-_', '+/'), false);

        return $decoded === false ? '' : $decoded;
    }

    public static function encode(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }
}
