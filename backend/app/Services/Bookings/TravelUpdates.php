<?php

namespace App\Services\Bookings;

use App\Models\Booking;
use App\Models\BookingStatusHistory;

/**
 * Zero-cost "live" travel updates: what an operator email changed (time, gate, platform…)
 * and a link to the official public status page. No third-party status API is used.
 */
final class TravelUpdates
{
    /** Booking fields whose change the traveller should hear about. */
    public const CHANGE_FIELDS = ['start_datetime', 'end_datetime', 'venue', 'location', 'destination', 'address', 'details', 'booking_status'];

    /** Key-fact labels that operators update on the day (gate, platform, delays…). */
    private const LIVE_DETAIL_PATTERN = '/\b(gate|terminal|platform|boarding|departure|arrival|delay|delayed|coach|berth|check-?in|chart|belt|stand)\b/i';

    public const IRCTC_PNR_URL = 'https://www.indianrail.gov.in/enquiry/PNR/PnrEnquiry.html?locale=en';

    /**
     * Live key facts that a later email added or changed.
     *
     * @param  list<array{label?: string, value?: string}>  $existing
     * @param  list<array{label?: string, value?: string}>  $incoming
     * @return array{old: array<string, string|null>, new: array<string, string>}|null
     */
    public function detailChanges(array $existing, array $incoming): ?array
    {
        $current = $this->byLabel($existing);
        $old = $new = [];
        foreach ($this->byLabel($incoming) as $key => [$label, $value]) {
            if (! preg_match(self::LIVE_DETAIL_PATTERN, $label)) {
                continue;
            }
            $before = $current[$key][1] ?? null;
            if ($before !== null && mb_strtolower($before) === mb_strtolower($value)) {
                continue;
            }
            $old[$label] = $before;
            $new[$label] = $value;
        }

        return $new === [] ? null : ['old' => $old, 'new' => $new];
    }

    /**
     * The latest operator change worth showing on the booking, or null.
     *
     * @return array{at: string|null, summary: string|null, fields: list<string>, changes: array<string, mixed>}|null
     */
    public function lastChange(?BookingStatusHistory $history): ?array
    {
        $changes = array_intersect_key((array) ($history?->changes ?? []), array_flip(self::CHANGE_FIELDS));
        if (isset($changes['booking_status']) && ($changes['booking_status']['new'] ?? null) !== 'cancelled') {
            unset($changes['booking_status']);
        }
        if ($changes === []) {
            return null;
        }

        return [
            'at' => $history->created_at?->toIso8601String(),
            'summary' => $history->reason,
            'fields' => array_keys($changes),
            'changes' => $changes,
        ];
    }

    /** Official public page with the live status of this trip, or null. */
    public function liveStatusUrl(Booking $booking): ?string
    {
        return match ($booking->subcategory) {
            'flight' => ($number = $this->flightNumber($booking))
                ? 'https://www.google.com/search?q='.rawurlencode("{$number} flight status")
                : null,
            'train' => ($number = $this->trainNumber($booking))
                ? 'https://www.google.com/search?q='.rawurlencode("{$number} train running status")
                : ($booking->booking_reference ? self::IRCTC_PNR_URL : null),
            default => null,
        };
    }

    public function flightNumber(Booking $booking): ?string
    {
        // Airline designator (two characters, at least one letter) + 1–4 digits: 6E 203, AI-101, UK0955.
        foreach ($this->labelled($booking, '/^flight\s*(no\.?|number|#|code)?$/i') as $value) {
            if (preg_match('/\b((?=[A-Z0-9]{2})(?:[A-Z]{2}|[A-Z]\d|\d[A-Z]))\s?-?\s?(\d{1,4})\b/', mb_strtoupper($value), $m)) {
                return $m[1].$m[2];
            }
        }
        // Titles are free text ("Flight to Goa on 12 Jan"): only accept unmistakable forms.
        if (preg_match('/\b((?:[A-Z]\d|\d[A-Z])\s?-?\s?(\d{1,4})|([A-Z]{2})-?(\d{2,4}))\b/', (string) $booking->title, $m)) {
            return preg_replace('/[\s-]/', '', $m[1]);
        }

        return null;
    }

    public function trainNumber(Booking $booking): ?string
    {
        $labelled = $this->labelled($booking, '/^train(\s*(no\.?|number|#|name|&\s*name|number\s*(&|and)\s*name))?$/i');
        foreach ([...$labelled, (string) $booking->title] as $text) {
            if (preg_match('/(?<!\d)(\d{5})(?!\d)/', $text, $m)) {
                return $m[1];
            }
        }

        return null;
    }

    /** @return list<string> key-fact values whose label matches */
    private function labelled(Booking $booking, string $labelPattern): array
    {
        $values = [];
        foreach ((array) ($booking->metadata['details'] ?? []) as $item) {
            if (preg_match($labelPattern, trim((string) ($item['label'] ?? ''))) && filled($item['value'] ?? null)) {
                $values[] = (string) $item['value'];
            }
        }

        return $values;
    }

    /** @return array<string, array{0: string, 1: string}> */
    private function byLabel(array $details): array
    {
        $out = [];
        foreach ($details as $item) {
            $label = trim((string) ($item['label'] ?? ''));
            $value = trim((string) ($item['value'] ?? ''));
            if ($label !== '' && $value !== '') {
                $out[mb_strtolower($label)] = [$label, $value];
            }
        }

        return $out;
    }
}
