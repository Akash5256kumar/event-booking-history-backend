<?php

namespace App\Services\Bookings;

use App\Models\Booking;
use App\Support\Normalizer;
use Carbon\CarbonImmutable;

/**
 * Deduplication (spec §15). Exact matches first; probabilistic only when no
 * reference exists on either side. Never matches on title + date alone.
 */
final class BookingMatcher
{
    public const TITLE_SIMILARITY = 0.85;

    public const FUZZY_WINDOW_MINUTES = 15;

    /**
     * @param  array  $data  validated booking data incl. provider_key / reference_key
     * @return array{0: Booking|null, 1: string|null} [match, match type exact|reference|probable]
     */
    public function find(int $userId, array $data): array
    {
        $base = fn () => Booking::query()->withTrashed()->where('user_id', $userId);
        $providerKey = $data['provider_key'] ?? null;
        $referenceKey = $data['reference_key'] ?? null;
        $start = isset($data['start_datetime']) ? CarbonImmutable::parse($data['start_datetime'])->utc() : null;

        if ($referenceKey !== null) {
            // 1. Exact: user + provider + reference.
            if ($providerKey !== null && ($b = $base()->where('provider_key', $providerKey)->where('reference_key', $referenceKey)->orderBy('id')->first())) {
                return [$b, 'exact'];
            }

            // 2. Secondary exact: same reference, same category, start within ±1 day.
            $candidates = $base()->where('reference_key', $referenceKey)
                ->when($data['category'] ?? null, fn ($q, $c) => $q->where('category', $c))
                ->orderBy('id')->get();
            if ($start !== null) {
                $hit = $candidates->first(fn (Booking $b) => $b->start_datetime !== null
                    && abs($b->start_datetime->diffInMinutes($start)) <= 1440);
                if ($hit) {
                    return [$hit, 'reference'];
                }
            } elseif ($candidates->count() === 1) {
                // Cancellation notices often omit the date: unique reference within the category is still exact.
                return [$candidates->first(), 'reference'];
            }

            return [null, null];
        }

        // 3. Probabilistic: no reference on either side.
        if ($start === null || empty($data['subcategory'])) {
            return [null, null];
        }
        $place = Normalizer::key($data['venue'] ?? null) ?? Normalizer::key($data['location'] ?? null);
        if ($place === null || empty($data['title'])) {
            return [null, null];
        }

        $candidates = $base()->whereNull('reference_key')
            ->where('subcategory', $data['subcategory'])
            ->whereBetween('start_datetime', [$start->subMinutes(self::FUZZY_WINDOW_MINUTES), $start->addMinutes(self::FUZZY_WINDOW_MINUTES)])
            ->orderBy('id')->get();

        foreach ($candidates as $b) {
            $candidatePlace = Normalizer::key($b->venue) ?? Normalizer::key($b->location);
            if ($candidatePlace === $place && self::similarity($b->title, $data['title']) >= self::TITLE_SIMILARITY) {
                return [$b, 'probable'];
            }
        }

        return [null, null];
    }

    public static function similarity(string $a, string $b): float
    {
        $a = mb_strtolower(trim(preg_replace('/\s+/', ' ', $a)));
        $b = mb_strtolower(trim(preg_replace('/\s+/', ' ', $b)));
        if ($a === '' || $b === '') {
            return 0.0;
        }
        similar_text($a, $b, $percent);

        return $percent / 100;
    }
}
