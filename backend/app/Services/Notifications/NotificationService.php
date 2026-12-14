<?php

namespace App\Services\Notifications;

use App\Models\User;
use App\Models\UserNotification;

/**
 * Single entrypoint for user notifications (in-app + FCM push).
 * PLACEHOLDER signature — implemented by the notifications module.
 */
class NotificationService
{
    /** Idempotent on (user, dedupeKey). Respects the user's notification preferences. */
    public function send(User $user, string $type, string $title, ?string $body = null, array $data = [], ?string $dedupeKey = null): ?UserNotification
    {
        return null;
    }
}
