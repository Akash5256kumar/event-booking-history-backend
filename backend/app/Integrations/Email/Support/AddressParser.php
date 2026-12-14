<?php

namespace App\Integrations\Email\Support;

/** Parses RFC 5322 "From" values: `"Name" <a@b.c>`, `Name <a@b.c>`, `a@b.c`. */
final class AddressParser
{
    /** @return array{0: string|null, 1: string|null} [email, name] */
    public static function parse(?string $value): array
    {
        $value = trim((string) $value);
        if ($value === '') {
            return [null, null];
        }
        if (preg_match('/^(.*)<([^>]+)>\s*$/s', $value, $m)) {
            $name = trim(trim($m[1]), "\"' ");

            return [self::email($m[2]), $name !== '' ? self::decodeMimeWord($name) : null];
        }

        return [self::email($value), null];
    }

    private static function email(string $value): ?string
    {
        $value = strtolower(trim($value));

        return filter_var($value, FILTER_VALIDATE_EMAIL) ? $value : null;
    }

    private static function decodeMimeWord(string $value): string
    {
        return str_contains($value, '=?') ? (iconv_mime_decode($value, ICONV_MIME_DECODE_CONTINUE_ON_ERROR, 'UTF-8') ?: $value) : $value;
    }
}
