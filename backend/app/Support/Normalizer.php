<?php

namespace App\Support;

/** Normalisation helpers shared by deduplication (bookings and events). */
final class Normalizer
{
    /** Lowercase alphanumerics only: "Air India Ltd." → "airindialtd". */
    public static function key(?string $value): ?string
    {
        if ($value === null) {
            return null;
        }
        $key = preg_replace('/[^a-z0-9]/', '', mb_strtolower(trim($value)));

        return $key === '' ? null : $key;
    }
}
