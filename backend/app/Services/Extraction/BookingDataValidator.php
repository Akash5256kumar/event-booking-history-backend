<?php

namespace App\Services\Extraction;

use App\Enums\BookingCategory;
use App\Enums\BookingSubcategory;
use App\Enums\PaymentStatus;
use Carbon\CarbonImmutable;
use Throwable;

/**
 * Deterministic validation of LLM / heuristic output (spec §13: never trust AI output).
 *
 * Invalid optional fields are dropped (set to null) and reported in `errors`;
 * the result is `valid` only when the minimum booking evidence is present:
 * title + category + (booking_reference OR start_datetime).
 */
final class BookingDataValidator
{
    public const MAX_PRICE = 10_000_000;

    /** Column length limits from the bookings migration. */
    private const LIMITS = [
        'title' => 255, 'provider' => 160, 'booking_reference' => 120, 'location' => 255,
        'destination' => 255, 'venue' => 255, 'address' => 500, 'seat' => 40, 'travel_class' => 60,
        'change_summary' => 500,
    ];

    public const SUBCATEGORY_CATEGORY = [
        'flight' => 'travel', 'train' => 'travel', 'bus' => 'travel', 'cab' => 'travel', 'car_rental' => 'travel',
        'hotel' => 'accommodation', 'resort' => 'accommodation', 'hostel' => 'accommodation', 'vacation_rental' => 'accommodation',
        'movie' => 'entertainment', 'concert' => 'entertainment', 'theatre' => 'entertainment', 'comedy' => 'entertainment',
        'restaurant' => 'entertainment',
        'cricket' => 'sports', 'football' => 'sports', 'other_sports' => 'sports',
        'conference' => 'professional', 'workshop' => 'professional', 'seminar' => 'professional',
        'exhibition' => 'professional', 'corporate_event' => 'professional', 'educational_event' => 'professional',
        'appointment' => 'other', 'other' => 'other',
        'streaming' => 'subscription', 'software' => 'subscription', 'membership' => 'subscription',
        'other_subscription' => 'subscription',
    ];

    /**
     * @param  array  $data  booking array (ExtractionSchema::BOOKING_FIELDS)
     * @param  string|null  $fallbackTimezone  used for datetimes without an offset
     * @return array{valid: bool, data: array, errors: array<string, string>}
     */
    public function validate(array $data, ?string $fallbackTimezone = null): array
    {
        $errors = [];
        $out = ExtractionSchema::emptyBooking();

        foreach (self::LIMITS as $field => $limit) {
            $out[$field] = $this->cleanString($data[$field] ?? null, $limit);
        }

        // Reference: printable token characters only (prevents markup / injection payloads in a key field).
        if ($out['booking_reference'] !== null) {
            $ref = strtoupper(preg_replace('/[^A-Za-z0-9\-\/]/', '', $out['booking_reference']) ?? '');
            if ($ref === '' || strlen($ref) < 3) {
                $errors['booking_reference'] = 'Reference is not a valid booking identifier.';
                $ref = null;
            }
            $out['booking_reference'] = $ref;
        }

        // Enums.
        $sub = $data['subcategory'] ?? null;
        if ($sub !== null && ! in_array($sub, BookingSubcategory::values(), true)) {
            $errors['subcategory'] = 'Unknown subcategory.';
            $sub = null;
        }
        $out['subcategory'] = $sub;

        $cat = $data['category'] ?? null;
        if ($cat !== null && ! in_array($cat, BookingCategory::values(), true)) {
            $errors['category'] = 'Unknown category.';
            $cat = null;
        }
        // Subcategory is more specific: derive / correct the category from it deterministically.
        if ($sub !== null && $sub !== 'other') {
            $cat = self::SUBCATEGORY_CATEGORY[$sub];
        }
        $out['category'] = $cat;

        $pay = $data['payment_status'] ?? null;
        $out['payment_status'] = in_array($pay, PaymentStatus::values(), true) ? $pay : null;
        if ($pay !== null && $out['payment_status'] === null) {
            $errors['payment_status'] = 'Unknown payment status.';
        }

        $srcStatus = $data['source_status'] ?? null;
        $out['source_status'] = in_array($srcStatus, ExtractionSchema::SOURCE_STATUSES, true) ? $srcStatus : null;
        if ($srcStatus !== null && $out['source_status'] === null) {
            $errors['source_status'] = 'Unknown status.';
        }

        $cycle = $data['billing_cycle'] ?? null;
        $out['billing_cycle'] = in_array($cycle, ExtractionSchema::BILLING_CYCLES, true) ? $cycle : null;
        if ($cycle !== null && $out['billing_cycle'] === null) {
            $errors['billing_cycle'] = 'Unknown billing cycle.';
        }

        // Timezone.
        $tz = $data['timezone'] ?? null;
        if ($tz !== null && ! in_array($tz, timezone_identifiers_list(), true)) {
            $errors['timezone'] = 'Unknown timezone.';
            $tz = null;
        }
        $out['timezone'] = $tz;
        $parseTz = $tz ?? $fallbackTimezone ?? config('booking.default_timezone');

        // Datetimes → UTC ISO-8601.
        foreach (['start_datetime', 'end_datetime'] as $field) {
            $value = $data[$field] ?? null;
            if ($value === null || $value === '') {
                continue;
            }
            $parsed = $this->parseDateTime($value, $parseTz);
            if ($parsed === null) {
                $errors[$field] = 'Not a valid ISO-8601 datetime.';
            } else {
                $out[$field] = $parsed->utc()->toIso8601String();
            }
        }
        if ($out['start_datetime'] && $out['end_datetime']
            && CarbonImmutable::parse($out['end_datetime'])->lt(CarbonImmutable::parse($out['start_datetime']))) {
            $errors['end_datetime'] = 'End is before start.';
            $out['end_datetime'] = null;
        }

        $bookingDate = $data['booking_date'] ?? null;
        if ($bookingDate !== null) {
            if (is_string($bookingDate) && preg_match('/^\d{4}-\d{2}-\d{2}/', $bookingDate)
                && checkdate((int) substr($bookingDate, 5, 2), (int) substr($bookingDate, 8, 2), (int) substr($bookingDate, 0, 4))) {
                $out['booking_date'] = substr($bookingDate, 0, 10);
            } else {
                $errors['booking_date'] = 'Not a valid date.';
            }
        }

        // Money.
        $price = $data['price'] ?? null;
        if ($price !== null) {
            if (is_string($price)) {
                $price = str_replace([',', ' '], '', $price);
            }
            if (is_numeric($price) && (float) $price >= 0 && (float) $price <= self::MAX_PRICE) {
                $out['price'] = number_format((float) $price, 2, '.', '');
            } else {
                $errors['price'] = 'Price out of range.';
            }
        }
        $currency = $data['currency'] ?? null;
        if ($currency !== null) {
            $currency = strtoupper(trim((string) $currency));
            if (preg_match('/^[A-Z]{3}$/', $currency)) {
                $out['currency'] = $currency;
            } else {
                $errors['currency'] = 'Currency must be an ISO-4217 code.';
            }
        }
        if ($out['price'] !== null && $out['currency'] === null) {
            $errors['currency'] = $errors['currency'] ?? 'Price without currency was dropped.';
            $out['price'] = null;
        }

        // URLs: https only.
        foreach (['ticket_url', 'provider_url'] as $field) {
            $url = $data[$field] ?? null;
            if ($url === null) {
                continue;
            }
            $url = trim((string) $url);
            if (strlen($url) <= 1000 && filter_var($url, FILTER_VALIDATE_URL) && str_starts_with(strtolower($url), 'https://')) {
                $out[$field] = $url;
            } else {
                $errors[$field] = 'Only https URLs are accepted.';
            }
        }

        // Passengers: list of short names.
        $passengers = $data['passengers'] ?? [];
        $out['passengers'] = is_array($passengers)
            ? array_values(array_filter(array_map(fn ($p) => is_string($p) ? $this->cleanString($p, 120) : null, array_slice($passengers, 0, 20))))
            : [];

        // Per-traveller seats and the free-form key facts.
        $out['passenger_details'] = $this->passengerDetails($data['passenger_details'] ?? []);
        $out['details'] = $this->details($data['details'] ?? []);

        // Minimum evidence for a booking.
        if ($out['title'] === null) {
            $errors['title'] = $errors['title'] ?? 'Title is required.';
        }
        if ($out['category'] === null) {
            $errors['category'] = $errors['category'] ?? 'Category is required.';
        }
        if ($out['booking_reference'] === null && $out['start_datetime'] === null) {
            $errors['booking_reference'] = $errors['booking_reference'] ?? 'A booking reference or start time is required.';
        }

        $valid = $out['title'] !== null && $out['category'] !== null
            && ($out['booking_reference'] !== null || $out['start_datetime'] !== null);

        return ['valid' => $valid, 'data' => $out, 'errors' => $errors];
    }

    /** @return list<array<string, ?string>> travellers with at least one known field */
    private function passengerDetails(mixed $items): array
    {
        if (! is_array($items)) {
            return [];
        }
        $out = [];
        foreach (array_slice($items, 0, 20) as $item) {
            if (! is_array($item)) {
                continue;
            }
            $row = [];
            foreach (ExtractionSchema::PASSENGER_FIELDS as $field) {
                $row[$field] = $this->cleanString($item[$field] ?? null, $field === 'name' ? 120 : 40);
            }
            if (array_filter($row) !== []) {
                $out[] = $row;
            }
        }

        return $out;
    }

    /** @return list<array{label: string, value: string}> */
    private function details(mixed $items): array
    {
        if (! is_array($items)) {
            return [];
        }
        $out = [];
        $seen = [];
        foreach ($items as $item) {
            $label = is_array($item) ? $this->cleanString($item['label'] ?? null, 60) : null;
            $value = is_array($item) ? $this->cleanString($item['value'] ?? null, 300) : null;
            $key = mb_strtolower((string) $label);
            if ($label === null || $value === null || isset($seen[$key])) {
                continue;
            }
            $seen[$key] = true;
            $out[] = ['label' => $label, 'value' => $value];
            if (count($out) === 25) {
                break;
            }
        }

        return $out;
    }

    private function cleanString(mixed $value, int $limit): ?string
    {
        if (! is_string($value) && ! is_numeric($value)) {
            return null;
        }
        // Strip control characters and tags, collapse whitespace.
        $value = strip_tags((string) $value);
        $value = preg_replace('/[\x00-\x1F\x7F]+/u', ' ', $value) ?? '';
        $value = trim(preg_replace('/\s+/u', ' ', $value) ?? '');

        return $value === '' ? null : mb_substr($value, 0, $limit);
    }

    private function parseDateTime(mixed $value, string $tz): ?CarbonImmutable
    {
        if (! is_string($value) || ! preg_match('/^\d{4}-\d{2}-\d{2}([T ]\d{2}:\d{2}(:\d{2}(\.\d+)?)?)?(Z|[+-]\d{2}:?\d{2})?$/', trim($value))) {
            return null;
        }
        try {
            $hasOffset = (bool) preg_match('/(Z|[+-]\d{2}:?\d{2})$/', trim($value));

            return $hasOffset ? CarbonImmutable::parse($value) : CarbonImmutable::parse($value, $tz);
        } catch (Throwable) {
            return null;
        }
    }
}
