<?php

namespace App\Services\Notifications;

use App\Jobs\Notifications\SendPushNotification;
use App\Models\User;
use App\Models\UserNotification;
use App\Models\UserPreference;
use Illuminate\Database\UniqueConstraintViolationException;

/**
 * Single entrypoint for user notifications (in-app + FCM push).
 */
class NotificationService
{
    /**
     * Idempotent on (user, dedupeKey). Respects the user's notification preferences
     * (`user_preferences.notification_settings[type]`, default enabled). Returns null when the
     * user disabled this type; returns the existing row (without re-pushing) for a repeated key.
     */
    public function send(User $user, string $type, string $title, ?string $body = null, array $data = [], ?string $dedupeKey = null): ?UserNotification
    {
        if (! $this->isEnabled($user, $type)) {
            return null;
        }

        if ($dedupeKey !== null) {
            $existing = $this->existing($user, $dedupeKey);
            if ($existing) {
                return $existing;
            }
        }

        $data['route'] ??= '/notifications';

        try {
            $notification = UserNotification::query()->create([
                'user_id' => $user->id,
                'type' => $type,
                'title' => mb_substr($title, 0, 255),
                'body' => $body !== null ? mb_substr($body, 0, 1000) : null,
                'data' => $data,
                'dedupe_key' => $dedupeKey !== null ? mb_substr($dedupeKey, 0, 191) : null,
            ]);
        } catch (UniqueConstraintViolationException) {
            // Concurrent sender won the race on (user_id, dedupe_key).
            return $this->existing($user, (string) $dedupeKey);
        }

        SendPushNotification::dispatch($notification->id)->afterCommit();

        return $notification;
    }

    public function isEnabled(User $user, string $type): bool
    {
        $settings = UserPreference::query()->where('user_id', $user->id)->value('notification_settings');
        $settings = is_string($settings) ? json_decode($settings, true) : $settings;

        return (bool) (($settings ?? [])[$type] ?? true);
    }

    private function existing(User $user, string $dedupeKey): ?UserNotification
    {
        return UserNotification::query()->where('user_id', $user->id)->where('dedupe_key', mb_substr($dedupeKey, 0, 191))->first();
    }
}
