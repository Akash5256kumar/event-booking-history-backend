<?php

namespace Database\Seeders;

use App\Models\EventCategory;
use App\Models\IntegrationProvider;
use Illuminate\Database\Seeder;

/** Idempotent reference data required in every environment (including production). */
class ReferenceDataSeeder extends Seeder
{
    public function run(): void
    {
        $providers = [
            ['key' => 'gmail', 'name' => 'Gmail', 'type' => 'email', 'configured' => filled(config('services.google.client_id'))],
            ['key' => 'outlook', 'name' => 'Microsoft Outlook', 'type' => 'email', 'configured' => filled(config('services.microsoft.client_id'))],
            ['key' => 'google_calendar', 'name' => 'Google Calendar', 'type' => 'calendar', 'configured' => filled(config('services.google.client_id'))],
            ['key' => 'ticketmaster', 'name' => 'Ticketmaster Discovery', 'type' => 'events', 'configured' => filled(config('services.ticketmaster.api_key'))],
            ['key' => 'predicthq', 'name' => 'PredictHQ', 'type' => 'events', 'configured' => filled(config('services.predicthq.access_token'))],
            ['key' => 'allevents', 'name' => 'AllEvents', 'type' => 'events', 'configured' => filled(config('services.allevents.api_key'))],
            ['key' => 'manual', 'name' => 'Organizer / Admin', 'type' => 'events', 'configured' => true],
        ];
        foreach ($providers as $p) {
            IntegrationProvider::query()->updateOrCreate(['key' => $p['key']], [
                'name' => $p['name'],
                'type' => $p['type'],
                'status' => $p['configured'] ? 'configured' : 'pending_authorization',
            ]);
        }

        $categories = [
            ['concerts', 'Concerts', 'concert', false], ['music', 'Music', 'music', false],
            ['sports', 'Sports', 'sports', false], ['business', 'Business', 'business', true],
            ['technology', 'Technology', 'technology', true], ['education', 'Education', 'education', true],
            ['conferences', 'Conferences', 'conference', true], ['workshops', 'Workshops', 'workshop', true],
            ['exhibitions', 'Exhibitions', 'exhibition', false], ['entertainment', 'Entertainment', 'entertainment', false],
            ['lifestyle', 'Lifestyle', 'lifestyle', false], ['food', 'Food & Drink', 'food', false],
        ];
        foreach ($categories as $i => [$slug, $name, $icon, $pro]) {
            EventCategory::query()->updateOrCreate(['slug' => $slug], [
                'name' => $name, 'icon' => $icon, 'sort_order' => $i, 'is_professional' => $pro, 'is_active' => true,
            ]);
        }
    }
}
