<?php

namespace App\Services\Notifications;

use App\Models\UserNotification;

/**
 * Builds the FCM v1 message. Data values are strings (FCM requirement) and limited to routing
 * identifiers — no booking references, prices, passenger names or email content.
 */
class PushPayloadBuilder
{
    private const DATA_KEYS = ['route', 'booking_id', 'event_id', 'account_id', 'reminder_id', 'calendar_id', 'reason'];

    public function build(UserNotification $notification): array
    {
        $data = ['type' => $notification->type, 'notification_id' => (string) $notification->id];
        foreach (self::DATA_KEYS as $key) {
            $value = $notification->data[$key] ?? null;
            if (is_scalar($value) && $value !== '') {
                $data[$key] = (string) $value;
            }
        }
        $data['route'] ??= '/notifications';

        return [
            'notification' => array_filter([
                'title' => mb_substr($notification->title, 0, 120),
                'body' => $notification->body ? mb_substr($notification->body, 0, 240) : null,
            ]),
            'data' => $data,
            'android' => [
                'priority' => 'high',
                'notification' => ['channel_id' => 'booking_updates', 'tag' => 'booking-notification-'.$notification->id],
            ],
            'apns' => [
                'headers' => ['apns-priority' => '10'],
                'payload' => ['aps' => ['sound' => 'default', 'thread-id' => $data['type']]],
            ],
        ];
    }
}
