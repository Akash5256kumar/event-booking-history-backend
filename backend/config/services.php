<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Third Party Services
    |--------------------------------------------------------------------------
    |
    | This file is for storing the credentials for third party services such
    | as Resend, Postmark, AWS, and more. This file provides the de facto
    | location for this type of information, allowing packages to have
    | a conventional file to locate the various service credentials.
    |
    */

    'postmark' => [
        'key' => env('POSTMARK_API_KEY'),
    ],

    'resend' => [
        'key' => env('RESEND_API_KEY'),
    ],

    'ses' => [
        'key' => env('AWS_ACCESS_KEY_ID'),
        'secret' => env('AWS_SECRET_ACCESS_KEY'),
        'region' => env('AWS_DEFAULT_REGION', 'us-east-1'),
    ],

    'slack' => [
        'notifications' => [
            'bot_user_oauth_token' => env('SLACK_BOT_USER_OAUTH_TOKEN'),
            'channel' => env('SLACK_BOT_USER_DEFAULT_CHANNEL'),
        ],
    ],

    'google' => [
        'client_id' => env('GOOGLE_CLIENT_ID'),
        'client_secret' => env('GOOGLE_CLIENT_SECRET'),
        'redirect' => env('GOOGLE_REDIRECT_URI'),
        'calendar_redirect' => env('GOOGLE_CALENDAR_REDIRECT_URI'),
        'pubsub_topic' => env('GOOGLE_PUBSUB_TOPIC'),
        'pubsub_audience' => env('GOOGLE_PUBSUB_AUDIENCE'),
        'pubsub_service_account' => env('GOOGLE_PUBSUB_SERVICE_ACCOUNT'),
        // Additional audiences accepted for Google Sign-In ID tokens (mobile client ids).
        'sign_in_client_ids' => array_filter([env('GOOGLE_CLIENT_ID'), env('GOOGLE_IOS_CLIENT_ID'), env('GOOGLE_ANDROID_CLIENT_ID')]),
    ],

    'zoho' => [
        'client_id' => env('ZOHO_CLIENT_ID'),
        'client_secret' => env('ZOHO_CLIENT_SECRET'),
        'redirect' => env('ZOHO_REDIRECT_URI', rtrim((string) env('APP_URL'), '/').'/api/v1/oauth/zoho/callback'),
    ],

    'microsoft' => [
        'client_id' => env('MICROSOFT_CLIENT_ID'),
        'client_secret' => env('MICROSOFT_CLIENT_SECRET'),
        'tenant' => env('MICROSOFT_TENANT_ID', 'common'),
        'redirect' => env('MICROSOFT_REDIRECT_URI'),
        'webhook_url' => env('MICROSOFT_WEBHOOK_URL'),
    ],

    'apple' => [
        'client_id' => env('APPLE_CLIENT_ID'),
    ],

    'ticketmaster' => [
        'api_key' => env('TICKETMASTER_API_KEY'),
        'base_url' => 'https://app.ticketmaster.com/discovery/v2',
    ],

    'predicthq' => [
        'access_token' => env('PREDICTHQ_ACCESS_TOKEN'),
        'base_url' => 'https://api.predicthq.com/v1',
    ],

    'allevents' => [
        'api_key' => env('ALLEVENTS_API_KEY'),
        'base_url' => 'https://developer.allevents.in/v1',
        // Each page is at most 10 events and costs credits; this caps calls per city per sync.
        'max_pages' => (int) env('ALLEVENTS_MAX_PAGES', 2),
    ],

    'firebase' => [
        'project_id' => env('FIREBASE_PROJECT_ID'),
        'credentials' => env('FIREBASE_CREDENTIALS'),
    ],

];
