<?php

namespace App\Services\Events;

use App\Support\Normalizer;
use Carbon\CarbonImmutable;

/** Text normalisation used for event dedupe and booking↔event matching. */
final class TextMatch
{
    private const CITY_ALIASES = [
        'bangalore' => 'bengaluru', 'bombay' => 'mumbai', 'newdelhi' => 'delhi', 'gurgaon' => 'gurugram',
        'calcutta' => 'kolkata', 'madras' => 'chennai', 'poona' => 'pune', 'mysore' => 'mysuru',
        'trivandrum' => 'thiruvananthapuram', 'baroda' => 'vadodara', 'panaji' => 'goa', 'panjim' => 'goa',
        'northgoa' => 'goa', 'southgoa' => 'goa', 'cochin' => 'kochi', 'navimumbai' => 'mumbai',
    ];

    public static function city(?string $city): ?string
    {
        $key = Normalizer::key($city);

        return $key === null ? null : (self::CITY_ALIASES[$key] ?? $key);
    }

    /** Lowercase words separated by single spaces. */
    public static function title(?string $title): string
    {
        $t = preg_replace('/[^\p{L}\p{N}]+/u', ' ', mb_strtolower((string) $title));

        return trim(preg_replace('/\s+/', ' ', $t));
    }

    /** 0..1 similarity of two titles (similar_text ratio on normalised strings). */
    public static function similarity(?string $a, ?string $b): float
    {
        $a = self::title($a);
        $b = self::title($b);
        if ($a === '' || $b === '') {
            return 0.0;
        }
        if ($a === $b) {
            return 1.0;
        }
        similar_text($a, $b, $percent);

        return round($percent / 100, 4);
    }

    /** Cross-provider dedupe key: normalised title + local start date + normalised city. */
    public static function dedupeHash(string $title, \DateTimeInterface $start, ?string $timezone, ?string $city): string
    {
        $tz = $timezone && in_array($timezone, \DateTimeZone::listIdentifiers(), true) ? $timezone : 'UTC';
        $localDate = CarbonImmutable::instance($start)->setTimezone($tz)->toDateString();

        return hash('sha256', implode('|', [Normalizer::key($title), $localDate, self::city($city)]));
    }
}
