<?php

/*
 * Business parameters. Values marked "SPEC OPEN ITEM" are safe defaults pending a product decision.
 */
return [
    'app_name' => env('APP_NAME', 'UniversalBooking'),
    'mobile_scheme' => env('MOBILE_APP_SCHEME', 'bookinghub'),
    'default_timezone' => env('BOOKING_DEFAULT_TIMEZONE', 'Asia/Kolkata'),
    'default_country' => 'IN',

    'ai' => [
        'provider' => env('AI_PROVIDER', 'heuristic'),
        'api_key' => env('AI_API_KEY'),
        'model' => env('AI_MODEL', 'claude-opus-5-5'),
        'openai' => [
            'api_key' => env('OPENAI_API_KEY'),
            'model' => env('OPENAI_MODEL', 'gpt-6.1-terra'),
        ],
        'high_confidence' => (float) env('AI_HIGH_CONFIDENCE', 0.85),
        'medium_confidence' => (float) env('AI_MEDIUM_CONFIDENCE', 0.6),
        'max_input_chars' => 60000,
        'timeout' => 90,
    ],

    // Spec §3: a forwarded/old confirmation is skipped when its original booking date
    // predates the account connection by more than this tolerance. SPEC OPEN ITEM.
    'historical_tolerance_minutes' => 10,

    'privacy' => [
        'raw_content_retention_days' => (int) env('RAW_CONTENT_RETENTION_DAYS', 30),
        'sync_log_retention_days' => 90,
    ],

    'documents' => [
        'disk' => env('DOCUMENTS_DISK', 'local_private'),
        'max_kb' => 10240,
        'mimes' => ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
        'signed_url_minutes' => 10,
    ],

    'reminders' => [
        'default_offsets' => [1440, 720, 180, 60],
    ],

    // Lifecycle defaults when an end time is unknown (spec §14.3). Minutes after start.
    'default_durations' => [
        'flight' => 180, 'train' => 360, 'bus' => 360, 'cab' => 60, 'car_rental' => 1440,
        'movie' => 180, 'concert' => 240, 'theatre' => 180, 'comedy' => 120,
        'cricket' => 480, 'football' => 150, 'other_sports' => 240,
        'conference' => 480, 'workshop' => 240, 'seminar' => 180, 'exhibition' => 480, 'corporate_event' => 240,
        'restaurant' => 120, 'appointment' => 60, 'educational_event' => 240,
        'hotel' => 1440, 'resort' => 1440, 'hostel' => 1440, 'vacation_rental' => 1440,
        'default' => 120,
    ],

    'sync' => [
        'fallback_poll_minutes' => (int) env('BOOKING_MAILBOX_POLL_MINUTES', 15),
        'event_sync_hours' => 6,
    ],
];
