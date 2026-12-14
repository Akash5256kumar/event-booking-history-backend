<?php

namespace App\Http\Resources;

use App\Models\User;
use App\Services\Auth\PreferenceService;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin User — expects `profile`, `preference`, `interests` loaded. */
class PreferencesResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $pref = $this->preference;

        return [
            'usage_type' => $this->profile?->usage_type?->value ?? 'personal',
            'interests' => $this->interests->pluck('slug')->values()->all(),
            'event_country' => $pref?->event_country,
            'event_city' => $pref?->event_city,
            'notifications' => array_merge(PreferenceService::defaultNotifications(), $pref?->notification_settings ?? []),
            'default_reminder_offsets' => $pref?->default_reminder_offsets ?? config('booking.reminders.default_offsets'),
            'category_reminder_offsets' => (object) ($pref?->category_reminder_offsets ?? []),
            'calendar_sync_enabled' => (bool) ($pref?->calendar_sync_enabled ?? false),
            'onboarding_completed' => $this->onboarding_completed_at !== null,
        ];
    }
}
