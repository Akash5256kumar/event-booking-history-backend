<?php

/*
 * Email integration (Gmail / Outlook) settings owned by the integrations module.
 * Credentials live in config/services.php; this file holds behaviour only.
 */
return [
    // Sandbox email providers for local demos/tests. Hard-disabled outside local/testing.
    'sandbox' => (bool) env('SANDBOX_INTEGRATIONS', false) && in_array(env('APP_ENV'), ['local', 'testing'], true),
    'sandbox_inbox_path' => storage_path('app/sandbox-inbox'),

    'oauth_state_ttl_minutes' => 10,

    'gmail' => [
        'api_base' => 'https://gmail.googleapis.com/gmail/v1/users/me',
        'authorize_url' => 'https://accounts.google.com/o/oauth2/v2/auth',
        'token_url' => 'https://oauth2.googleapis.com/token',
        'revoke_url' => 'https://oauth2.googleapis.com/revoke',
        'scopes' => ['openid', 'email', 'https://www.googleapis.com/auth/gmail.readonly'],
        'watch_renew_within_hours' => 48,
    ],

    'outlook' => [
        'graph_base' => 'https://graph.microsoft.com/v1.0',
        'login_base' => 'https://login.microsoftonline.com',
        'scopes' => ['offline_access', 'User.Read', 'Mail.Read'],
        'subscription_minutes' => 4200,
        'subscription_renew_within_hours' => 24,
        'lifecycle_url' => env('MICROSOFT_LIFECYCLE_WEBHOOK_URL') ?: (env('MICROSOFT_WEBHOOK_URL') ? rtrim(env('MICROSOFT_WEBHOOK_URL'), '/').'/lifecycle' : null),
        // Safety cap for the initial (non-importing) delta round on very large inboxes.
        'max_delta_pages' => 2000,
    ],

    'zoho' => [
        // Accounts server used to start sign-in; Zoho redirects people to their own data centre.
        'accounts_base' => 'https://accounts.zoho.com',
        // Data centres we accept back from the callback (multi-DC); the mail API host is derived from it.
        'accounts_hosts' => [
            'accounts.zoho.com', 'accounts.zoho.eu', 'accounts.zoho.in', 'accounts.zoho.com.au',
            'accounts.zoho.jp', 'accounts.zoho.ca', 'accounts.zohocloud.ca', 'accounts.zoho.sa',
            'accounts.zoho.uk', 'accounts.zoho.com.cn',
        ],
        'scopes' => ['ZohoMail.accounts.READ', 'ZohoMail.folders.READ', 'ZohoMail.messages.READ'],
        'page_size' => 200,
        // Safety cap on inbox pages read in one incremental or history pass.
        'max_pages' => 500,
    ],

    'jwks' => [
        'google' => 'https://www.googleapis.com/oauth2/v3/certs',
        'apple' => 'https://appleid.apple.com/auth/keys',
        'cache_minutes' => 60,
    ],

    'http_timeout' => 30,

    'attachments' => [
        'max_bytes' => 5 * 1024 * 1024,
        'mime_types' => ['application/pdf', 'image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/gif'],
    ],

    'sync' => [
        // AccountSyncFailed fires once when a failure streak reaches this length.
        'failure_alert_threshold' => 3,
    ],

    // Cheap pre-filter (spec §3/§12): mail that matches none of these in subject/sender/body
    // and carries no PDF is ignored before any AI call. Intentionally generous.
    'prefilter_keywords' => [
        'subscription', 'subscribed', 'renewal', 'renewed', 'membership', 'billing',
        'booking', 'booked', 'reservation', 'reserved', 'ticket', 'pnr', 'itinerary', 'confirmation', 'confirmed',
        'e-ticket', 'eticket', 'check-in', 'checkin', 'check in', 'order', 'invoice', 'receipt', 'cancelled', 'canceled',
        'cancellation', 'refund', 'boarding', 'hotel', 'flight', 'airline', 'train', 'irctc', 'railway', 'bus', 'cab',
        'movie', 'cinema', 'show', 'concert', 'event', 'registration', 'registered', 'appointment', 'table', 'dining',
        'restaurant', 'stay', 'voucher', 'seat', 'journey', 'trip', 'travel', 'conference', 'workshop', 'webinar',
        'summit', 'match', 'stadium', 'rescheduled', 'modified', 'payment', 'paid', 'guest', 'rsvp', 'pass',
        'delayed', 'delay', 'retimed', 'schedule change', 'gate change', 'platform', 'departure',
    ],
];
