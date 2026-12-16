<?php

namespace App\Services\Extraction;

use App\Enums\BookingCategory;
use App\Enums\BookingSubcategory;
use App\Enums\EmailClassification;
use App\Enums\PaymentStatus;

/**
 * The structured-output contract between the LLM and the backend.
 *
 * Strict JSON schema: every key is required, unknown keys are rejected
 * (additionalProperties: false) and "unknown" is expressed as null. The
 * backend still re-validates everything (BookingDataValidator) — the schema
 * only constrains shape, never trust.
 */
final class ExtractionSchema
{
    /** Bump when the prompt or schema changes; stored on extracted_data.prompt_version. */
    public const PROMPT_VERSION = 'v1.1';

    /** Booking-level status the source document asserts (not our lifecycle status). */
    public const SOURCE_STATUSES = ['confirmed', 'pending', 'cancelled', 'modified', 'refunded', 'partially_refunded', 'failed'];

    /** Fields of the `booking` object, in schema order. */
    public const BOOKING_FIELDS = [
        'title', 'category', 'subcategory', 'provider', 'booking_reference', 'booking_date',
        'start_datetime', 'end_datetime', 'timezone', 'location', 'destination', 'venue', 'address',
        'price', 'currency', 'payment_status', 'source_status', 'ticket_url', 'provider_url',
        'passengers', 'seat', 'travel_class', 'billing_cycle', 'change_summary',
        'passenger_details', 'details',
    ];

    /** Fields of each `passenger_details` item. */
    public const PASSENGER_FIELDS = ['name', 'age', 'gender', 'coach', 'seat', 'berth', 'status'];

    /** Recurring billing periods for subscriptions. */
    public const BILLING_CYCLES = ['weekly', 'monthly', 'quarterly', 'half_yearly', 'yearly'];

    /** Classifications that describe something the user actually booked. */
    public const BOOKING_CLASSIFICATIONS = [
        'booking_confirmation', 'ticket_confirmation', 'hotel_reservation', 'flight_confirmation',
        'train_reservation', 'bus_reservation', 'event_registration', 'restaurant_reservation',
        'appointment', 'booking_cancellation', 'booking_modification', 'refund_notification', 'payment_receipt',
        'subscription_confirmation',
    ];

    /** Never bookings, whatever the content claims (spec §13). */
    public const NON_BOOKING_CLASSIFICATIONS = ['event_announcement', 'promotional', 'other'];

    /** @return array<string, mixed> */
    public static function jsonSchema(): array
    {
        $nullableString = ['type' => ['string', 'null']];
        $nullableEnum = fn (array $values) => ['anyOf' => [['type' => 'string', 'enum' => $values], ['type' => 'null']]];

        $booking = [
            'type' => 'object',
            'additionalProperties' => false,
            'required' => self::BOOKING_FIELDS,
            'properties' => [
                'title' => $nullableString + ['description' => 'Short human title, e.g. "Delhi → Mumbai flight".'],
                'category' => $nullableEnum(BookingCategory::values()),
                'subcategory' => $nullableEnum(BookingSubcategory::values()),
                'provider' => $nullableString + ['description' => 'Airline, hotel, operator, venue or organiser that issued the booking.'],
                'booking_reference' => $nullableString + ['description' => 'PNR / booking id / confirmation number exactly as printed.'],
                'booking_date' => $nullableString + ['description' => 'Date the booking was made, YYYY-MM-DD.'],
                'start_datetime' => $nullableString + ['description' => 'ISO-8601 with offset.'],
                'end_datetime' => $nullableString + ['description' => 'ISO-8601 with offset.'],
                'timezone' => $nullableString + ['description' => 'IANA timezone of the start location.'],
                'location' => $nullableString,
                'destination' => $nullableString,
                'venue' => $nullableString,
                'address' => $nullableString,
                'price' => ['type' => ['number', 'null'], 'description' => 'Total amount paid, number without currency symbol.'],
                'currency' => $nullableString + ['description' => 'ISO-4217 code.'],
                'payment_status' => $nullableEnum(PaymentStatus::values()),
                'source_status' => $nullableEnum(self::SOURCE_STATUSES),
                'ticket_url' => $nullableString,
                'provider_url' => $nullableString,
                'passengers' => ['type' => 'array', 'items' => ['type' => 'string']],
                'seat' => $nullableString,
                'travel_class' => $nullableString,
                'billing_cycle' => $nullableEnum(self::BILLING_CYCLES),
                'change_summary' => $nullableString + ['description' => 'For modifications/cancellations: what changed, one sentence.'],
                'passenger_details' => [
                    'type' => 'array',
                    'description' => 'One item per traveller or guest, with their own seat/coach/berth as printed.',
                    'items' => [
                        'type' => 'object',
                        'additionalProperties' => false,
                        'required' => self::PASSENGER_FIELDS,
                        'properties' => array_fill_keys(self::PASSENGER_FIELDS, $nullableString),
                    ],
                ],
                'details' => [
                    'type' => 'array',
                    'description' => 'Every other fact the traveller would need without reopening the email, as short label/value pairs.',
                    'items' => [
                        'type' => 'object',
                        'additionalProperties' => false,
                        'required' => ['label', 'value'],
                        'properties' => [
                            'label' => ['type' => 'string', 'description' => 'Short label, e.g. "Train number", "Gate", "Room type".'],
                            'value' => ['type' => 'string', 'description' => 'Value exactly as printed.'],
                        ],
                    ],
                ],
            ],
        ];

        return [
            'type' => 'object',
            'additionalProperties' => false,
            'required' => ['classification', 'is_booking', 'confidence', 'is_forwarded', 'original_sent_at', 'booking', 'missing_fields'],
            'properties' => [
                'classification' => ['type' => 'string', 'enum' => EmailClassification::values()],
                'is_booking' => ['type' => 'boolean'],
                'confidence' => ['type' => 'number', 'description' => '0.0 – 1.0'],
                'is_forwarded' => ['type' => 'boolean'],
                'original_sent_at' => $nullableString + ['description' => 'For forwarded messages: the original sent date, ISO-8601.'],
                'booking' => $booking,
                'missing_fields' => ['type' => 'array', 'items' => ['type' => 'string']],
            ],
        ];
    }

    /** An all-null booking object (used by the heuristic extractor and failure paths). */
    public static function emptyBooking(): array
    {
        $booking = array_fill_keys(self::BOOKING_FIELDS, null);
        $booking['passengers'] = [];
        $booking['passenger_details'] = [];
        $booking['details'] = [];

        return $booking;
    }
}
