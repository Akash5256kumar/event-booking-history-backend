<?php

namespace App\Services\Auth;

use App\Enums\NotificationType;
use App\Models\EventCategory;
use App\Models\User;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;

class PreferenceService
{
    public static function defaultNotifications(): array
    {
        return array_fill_keys(array_column(NotificationType::cases(), 'value'), true);
    }

    public function update(User $user, array $data): void
    {
        DB::transaction(function () use ($user, $data): void {
            $locked = User::query()->lockForUpdate()->findOrFail($user->id);
            if (isset($data['usage_type'])) {
                $locked->profile()->updateOrCreate([], ['usage_type' => $data['usage_type']]);
            }
            if (array_key_exists('interests', $data)) {
                $locked->interests()->sync(EventCategory::query()->whereIn('slug', $data['interests'])->pluck('id'));
            }
            if (($data['onboarding_completed'] ?? false) && $locked->onboarding_completed_at === null) {
                $locked->forceFill(['onboarding_completed_at' => now()])->save();
            }

            $preferences = Arr::only($data, ['event_country', 'event_city', 'calendar_sync_enabled', 'default_reminder_offsets', 'category_reminder_offsets']);
            if (isset($data['notifications'])) {
                $preferences['notification_settings'] = array_replace($locked->preference?->notification_settings ?? [], $data['notifications']);
            }
            if ($preferences !== []) {
                $locked->preference()->updateOrCreate([], $preferences);
            }
        });
    }
}
