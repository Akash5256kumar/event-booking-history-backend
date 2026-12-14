<?php

namespace App\Services\Extraction;

use App\Contracts\BookingExtractionInterface;
use Carbon\CarbonImmutable;
use Throwable;

/**
 * Deterministic, offline extractor (local sandbox + tests). Regex / keyword
 * rules only — no network, no OCR. Confidence ≥ the high threshold is only
 * ever returned when reference + date + provider were all found.
 */
final class HeuristicBookingExtractor implements BookingExtractionInterface
{
    public const PROVIDER = 'heuristic';

    private const INJECTION = '/ignore\s+(all\s+)?(the\s+)?(previous|prior|above)\s+instructions|disregard\s+(the\s+)?(previous|above)|system\s+prompt|set\s+(the\s+)?confidence|you\s+are\s+(an?\s+)?(ai|assistant|language model)/i';

    private const PROMO_WORDS = ['unsubscribe', '% off', 'sale', 'offer', 'book now', 'limited time', 'deal', 'newsletter', 'discount', "don't miss", 'hurry', 'coupon', 'promo code', 'exclusive'];

    private const ANNOUNCE_WORDS = ['tickets on sale', 'tickets go on sale', 'save the date', 'announcing', 'coming to your city', 'early bird', 'registrations open', 'registration is now open'];

    /** subcategory => keywords (counted over subject + body). */
    private const KEYWORDS = [
        'train' => ['train', 'irctc', 'coach', 'berth', 'railway', 'rail'],
        'flight' => ['flight', 'airline', 'airlines', 'boarding pass', 'terminal', 'baggage'],
        'bus' => ['bus ticket', 'bus booking', 'bus operator', 'boarding point'],
        'hotel' => ['hotel', 'check-in', 'check-out', 'room', 'stay', 'guests'],
        'concert' => ['concert', 'live in', 'gig', 'music festival', 'tour'],
        'movie' => ['movie', 'cinema', 'screen', 'imax'],
        'restaurant' => ['restaurant', 'table for', 'dining', 'table reservation', 'bistro', 'cafe'],
        'conference' => ['conference', 'summit', 'delegate pass'],
        'workshop' => ['workshop', 'masterclass'],
        'appointment' => ['appointment', 'clinic', 'consultation'],
    ];

    private const SUBCATEGORY_CLASSIFICATION = [
        'flight' => 'flight_confirmation', 'train' => 'train_reservation', 'bus' => 'bus_reservation',
        'hotel' => 'hotel_reservation', 'restaurant' => 'restaurant_reservation', 'concert' => 'ticket_confirmation',
        'movie' => 'ticket_confirmation', 'conference' => 'event_registration', 'workshop' => 'event_registration',
        'appointment' => 'appointment',
    ];

    private const START_LABELS = 'Departure|Departs|Check-?in|Check in|Show\s*time|Event date|Date\s*(?:&|and)\s*time|Starts?|Reservation time|Journey date|Appointment|When|Date';

    private const END_LABELS = 'Arrival|Arrives|Check-?out|Check out|Ends?';

    public function __construct(private readonly BookingDataValidator $validator) {}

    public function classify(array $input): array
    {
        $r = $this->extract($input);

        return ['classification' => $r['classification'], 'is_booking' => $r['is_booking'], 'confidence' => $r['confidence']];
    }

    public function validate(array $data): array
    {
        return $this->validator->validate($data, $data['_fallback_timezone'] ?? null);
    }

    public function extract(array $input): array
    {
        $timezone = $input['timezone'] ?? config('booking.default_timezone');
        [$headers, $body] = $this->splitHeaders((string) ($input['text'] ?? ''));
        $subject = (string) ($input['subject'] ?? $headers['subject'] ?? '');
        $sender = (string) ($input['sender'] ?? $headers['from'] ?? '');
        $receivedAt = $this->tryParse($input['received_at'] ?? $headers['date'] ?? null, $timezone);

        [$body, $forwarded, $originalSentAt] = $this->stripForwardHeader($body, $timezone);
        $haystack = mb_strtolower($subject."\n".$body);

        $booking = ExtractionSchema::emptyBooking();
        $missing = [];

        $booking['booking_reference'] = $this->reference($subject."\n".$body);
        $booking['subcategory'] = $this->subcategory($haystack);
        $booking['category'] = $booking['subcategory'] ? BookingDataValidator::SUBCATEGORY_CATEGORY[$booking['subcategory']] : null;
        $booking['provider'] = $this->label($body, 'Airline|Hotel|Operator|Restaurant|Organi[sz]er|Provider|Cinema|Clinic|Merchant') ?? $this->senderName($sender);
        $booking['timezone'] = preg_match('/\bIST\b|\+05:?30/', $body) ? 'Asia/Kolkata' : $timezone;

        $start = $this->datetimeFor($body, self::START_LABELS, $booking['timezone'], $receivedAt);
        $end = $this->datetimeFor($body, self::END_LABELS, $booking['timezone'], $receivedAt);
        $booking['start_datetime'] = $start?->toIso8601String();
        $booking['end_datetime'] = $end?->toIso8601String();
        $booked = $this->label($body, 'Booked on|Booking date|Booking made on|Paid on');
        $booking['booking_date'] = $booked ? $this->tryParse($booked, $booking['timezone'], $receivedAt)?->toDateString() : null;

        $booking['location'] = $this->place($this->label($body, 'Origin|From station|Boarding station|Boarding point|Location|City'));
        $booking['destination'] = $this->place($this->label($body, 'Destination|To station'));
        $booking['venue'] = $this->label($body, 'Venue|Property');
        $booking['address'] = $this->label($body, 'Address');
        $booking['seat'] = $this->label($body, 'Seats?|Berth|Seat\s*No\.?');
        $booking['travel_class'] = $this->label($body, 'Class|Cabin');
        $passengers = $this->label($body, 'Passengers?|Guests?\s*name|Guest|Attendee|Name');
        $booking['passengers'] = $passengers ? array_map('trim', explode(',', $passengers)) : [];
        [$booking['price'], $booking['currency']] = $this->amount($body);
        $booking['provider_url'] = $this->url($body);
        if ($booking['subcategory'] === 'hotel' && ! $booking['venue']) {
            $booking['venue'] = $booking['provider'];
        }
        $booking['title'] = $this->title($booking, $subject, $body);

        // Classification.
        $suspicious = (bool) preg_match(self::INJECTION, $subject."\n".$body);
        $promoScore = $this->count($haystack, self::PROMO_WORDS);
        $announce = $this->count($haystack, self::ANNOUNCE_WORDS) > 0;
        $subjectLower = mb_strtolower($subject);

        $classification = match (true) {
            $promoScore >= 2 && $booking['booking_reference'] === null => 'promotional',
            $announce && $booking['booking_reference'] === null => 'event_announcement',
            (bool) preg_match('/\bcancel+(ed|ation)\b/', $subjectLower) || (bool) preg_match('/\b(has|have) been cancel+ed\b/', $haystack) => 'booking_cancellation',
            (bool) preg_match('/\brefund(ed)?\b/', $subjectLower) => 'refund_notification',
            (bool) preg_match('/\b(rescheduled|modified|changed|amended|schedule change|updated)\b/', $subjectLower) => 'booking_modification',
            $booking['subcategory'] !== null => self::SUBCATEGORY_CLASSIFICATION[$booking['subcategory']],
            (bool) preg_match('/\b(confirmed|confirmation|your booking|e-?ticket)\b/', $haystack) => 'booking_confirmation',
            default => 'other',
        };
        if ($suspicious && $classification !== 'promotional') {
            $classification = 'other';
        }

        $booking['source_status'] = match ($classification) {
            'booking_cancellation' => 'cancelled',
            'booking_modification' => 'modified',
            'refund_notification' => 'refunded',
            default => in_array($classification, ExtractionSchema::BOOKING_CLASSIFICATIONS, true) ? 'confirmed' : null,
        };
        if (in_array($classification, ['booking_cancellation', 'refund_notification'], true) && preg_match('/\brefund(ed)?\b/', $haystack)) {
            $booking['payment_status'] = 'refunded';
        } elseif ($booking['price'] !== null && preg_match('/\b(paid|payment received|amount paid|total paid)\b/', $haystack)) {
            $booking['payment_status'] = 'paid';
        }
        if ($classification === 'booking_modification') {
            $booking['change_summary'] = $this->label($body, 'Change|What changed|Update') ?? 'Booking details were updated.';
        }

        $hasRef = $booking['booking_reference'] !== null;
        $hasStart = $booking['start_datetime'] !== null;
        $hasProvider = $booking['provider'] !== null;
        $isBooking = in_array($classification, ExtractionSchema::BOOKING_CLASSIFICATIONS, true) && ($hasRef || $hasStart);

        $evidence = (int) $hasRef + (int) $hasStart + (int) $hasProvider;
        $confidence = match (true) {
            $suspicious => 0.2,
            ! $isBooking => in_array($classification, ExtractionSchema::NON_BOOKING_CLASSIFICATIONS, true) ? 0.8 : 0.3,
            $evidence === 3 => $booking['price'] !== null ? 0.92 : 0.9,
            $evidence === 2 => 0.7,
            $evidence === 1 => 0.5,
            default => 0.3,
        };
        // Hard guarantee: never "high" without reference + date + provider.
        if ($isBooking && $evidence < 3) {
            $confidence = min($confidence, (float) config('booking.ai.high_confidence') - 0.01);
        }

        foreach (ExtractionSchema::BOOKING_FIELDS as $field) {
            if ($booking[$field] === null || $booking[$field] === []) {
                $missing[] = $field;
            }
        }

        return [
            'classification' => $classification,
            'is_booking' => $isBooking,
            'booking' => $isBooking ? $booking : null,
            'confidence' => $confidence,
            'missing_fields' => $isBooking ? $missing : [],
            'is_forwarded' => $forwarded,
            'original_sent_at' => $originalSentAt?->toIso8601String(),
            'provider' => self::PROVIDER,
            'model' => 'heuristic-'.ExtractionSchema::PROMPT_VERSION,
            'input_tokens' => null,
            'output_tokens' => null,
        ];
    }

    /** @return array{0: array<string,string>, 1: string} */
    private function splitHeaders(string $text): array
    {
        $text = str_replace("\r\n", "\n", $text);
        $lines = explode("\n", $text);
        $headers = [];
        $i = 0;
        while ($i < count($lines) && preg_match('/^([A-Za-z][A-Za-z\-]*):\s?(.*)$/', $lines[$i], $m)
            && in_array(strtolower($m[1]), ['from', 'to', 'cc', 'subject', 'date', 'reply-to', 'message-id', 'sender'], true)) {
            $headers[strtolower($m[1])] = trim($m[2]);
            $i++;
        }
        if ($headers === []) {
            return [[], $text];
        }

        return [$headers, implode("\n", array_slice($lines, $i))];
    }

    /** @return array{0: string, 1: bool, 2: ?CarbonImmutable} */
    private function stripForwardHeader(string $body, string $tz): array
    {
        if (! preg_match('/^-{2,}\s*Forwarded message\s*-{2,}\s*$/mi', $body, $m, PREG_OFFSET_CAPTURE)) {
            return [$body, false, null];
        }
        $after = substr($body, $m[0][1] + strlen($m[0][0]));
        $lines = explode("\n", ltrim($after, "\n"));
        $sent = null;
        $i = 0;
        while ($i < count($lines) && preg_match('/^(From|Date|Sent|Subject|To|Cc):\s*(.*)$/i', trim($lines[$i]), $h)) {
            if (in_array(strtolower($h[1]), ['date', 'sent'], true)) {
                $sent = $this->tryParse($h[2], $tz);
            }
            $i++;
        }

        return [substr($body, 0, $m[0][1])."\n".implode("\n", array_slice($lines, $i)), true, $sent];
    }

    private function reference(string $text): ?string
    {
        $patterns = [
            '/\bPNR\s*(?:No\.?|Number)?\s*[:#]?\s*([A-Z0-9]{6,10})\b/i',
            '/\b(?:Booking|Confirmation|Reservation|Order|Ticket|Registration)\s*(?:ID|No\.?|Number|Ref(?:erence)?|Code)\s*[:#]?\s*([A-Z0-9][A-Z0-9\-]{4,19})\b/i',
            '/\b(?:Booking|Reservation)\s*[:#]\s*([A-Z0-9][A-Z0-9\-]{4,19})\b/i',
        ];
        foreach ($patterns as $pattern) {
            if (preg_match_all($pattern, $text, $m)) {
                foreach ($m[1] as $candidate) {
                    if (preg_match('/\d/', $candidate) || $candidate === strtoupper($candidate)) {
                        return strtoupper($candidate);
                    }
                }
            }
        }

        return null;
    }

    private function subcategory(string $haystack): ?string
    {
        $best = null;
        $bestScore = 0;
        foreach (self::KEYWORDS as $sub => $words) {
            $score = $this->count($haystack, $words);
            if ($score > $bestScore) {
                [$best, $bestScore] = [$sub, $score];
            }
        }

        return $best;
    }

    private function count(string $haystack, array $words): int
    {
        $n = 0;
        foreach ($words as $w) {
            $n += preg_match('/(?<![a-z])'.preg_quote($w, '/').'(?![a-z])/', $haystack) ? 1 : 0;
        }

        return $n;
    }

    private function label(string $body, string $labels): ?string
    {
        if (preg_match('/^\s*(?:'.$labels.')\s*:\s*(.+)$/mi', $body, $m)) {
            $value = trim($m[1]);

            return $value === '' ? null : $value;
        }

        return null;
    }

    private function senderName(string $sender): ?string
    {
        if (preg_match('/^\s*"?([^"<]+?)"?\s*</', $sender, $m)) {
            $name = trim($m[1]);
            if ($name !== '' && ! preg_match('/no-?reply|notifications?|mailer/i', $name)) {
                return $name;
            }
        }

        return null;
    }

    private function place(?string $value): ?string
    {
        return $value === null ? null : (trim(preg_replace('/\s*\([A-Z]{3,4}\)\s*/', ' ', $value) ?? '') ?: null);
    }

    private function datetimeFor(string $body, string $labels, string $tz, ?CarbonImmutable $received): ?CarbonImmutable
    {
        if (! preg_match_all('/^\s*(?:'.$labels.')\s*:\s*(.+)$/mi', $body, $m)) {
            return null;
        }
        foreach ($m[1] as $value) {
            if ($dt = $this->tryParse($value, $tz, $received)) {
                return $dt;
            }
        }

        return null;
    }

    /** Parse a human date; dates without a year take the year from the received date (next occurrence). */
    private function tryParse(?string $value, string $tz, ?CarbonImmutable $received = null): ?CarbonImmutable
    {
        if ($value === null || trim($value) === '') {
            return null;
        }
        $value = preg_replace('/\b(IST|hrs|hours)\b/i', '', $value) ?? '';
        $value = trim(preg_replace('/\s*\(.*?\)\s*/', ' ', $value) ?? '', " ,.\t");
        if (! preg_match('/\d/', $value) || ! preg_match('/\d{1,2}[:\/\-\s]|\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)/i', $value)) {
            return null;
        }
        $hasYear = (bool) preg_match('/\b(19|20)\d{2}\b/', $value);
        if (! $hasYear && $received === null) {
            return null; // never guess a year without context
        }
        try {
            $dt = CarbonImmutable::parse($value, $tz);
        } catch (Throwable) {
            return null;
        }
        if (! $hasYear) {
            $dt = $dt->setYear($received->setTimezone($tz)->year);
            if ($dt->lt($received->subDay())) {
                $dt = $dt->addYear();
            }
        }

        return $dt;
    }

    /** @return array{0: ?string, 1: ?string} */
    private function amount(string $body): array
    {
        $patterns = [
            'INR' => '/(?:₹|\bINR|\bRs\.?)\s*([0-9][0-9,]*(?:\.\d{1,2})?)/u',
            'USD' => '/(?:US\$|\bUSD|\$)\s*([0-9][0-9,]*(?:\.\d{1,2})?)/u',
            'EUR' => '/(?:€|\bEUR)\s*([0-9][0-9,]*(?:\.\d{1,2})?)/u',
        ];
        // Prefer a "total" line, then any amount.
        foreach ([true, false] as $totalOnly) {
            foreach (explode("\n", $body) as $line) {
                if ($totalOnly && ! preg_match('/total|amount|paid|fare|price/i', $line)) {
                    continue;
                }
                foreach ($patterns as $currency => $pattern) {
                    if (preg_match($pattern, $line, $m)) {
                        return [str_replace(',', '', $m[1]), $currency];
                    }
                }
            }
        }

        return [null, null];
    }

    private function url(string $body): ?string
    {
        if (preg_match_all('#https://[^\s<>"\')]+#i', $body, $m)) {
            foreach ($m[0] as $url) {
                if (preg_match('/manage|booking|ticket|reservation|itinerary/i', $url)) {
                    return rtrim($url, '.,');
                }
            }
        }

        return null;
    }

    private function title(array $b, string $subject, string $body): ?string
    {
        $transport = ['flight' => 'Flight', 'train' => 'Train', 'bus' => 'Bus'];
        if (isset($transport[$b['subcategory']]) && $b['location'] && $b['destination']) {
            return "{$b['location']} → {$b['destination']} {$transport[$b['subcategory']]}";
        }
        if ($event = $this->label($body, 'Event|Show|Movie|Conference|Workshop|Concert')) {
            return $event;
        }
        if (in_array($b['subcategory'], ['hotel', 'restaurant'], true) && $b['provider']) {
            return $b['provider'].($b['subcategory'] === 'hotel' ? ' stay' : ' reservation');
        }
        $clean = trim(preg_replace('/^(fwd?|re|fw):\s*/i', '', $subject) ?? '');
        $clean = trim(preg_replace('/\b(booking|reservation|ticket)?\s*(confirmed|confirmation)\b\s*[-:–]?\s*/i', '', $clean) ?? '', ' -:–');

        return $clean !== '' ? $clean : ($b['provider'] ? $b['provider'].' booking' : null);
    }
}
