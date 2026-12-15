<?php

namespace App\Jobs\Notifications;

use App\Integrations\Push\FcmClient;
use App\Models\NotificationLog;
use App\Models\UserDevice;
use App\Models\UserNotification;
use App\Services\Notifications\PushPayloadBuilder;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\Middleware\WithoutOverlapping;

/**
 * Delivers one in-app notification to every device of its user via FCM and writes a
 * notification_logs row per device. Devices already delivered are skipped on retry.
 */
class SendPushNotification implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable;

    public int $tries = 3;

    /** @var list<int> */
    public array $backoff = [10, 60, 300];

    public function __construct(public readonly int $notificationId)
    {
        $this->onQueue('high');
    }

    public function middleware(): array
    {
        return [(new WithoutOverlapping((string) $this->notificationId))->releaseAfter(20)->expireAfter(180)];
    }

    public function handle(FcmClient $fcm, PushPayloadBuilder $builder): void
    {
        $notification = UserNotification::query()->find($this->notificationId);
        if ($notification === null) {
            return;
        }

        $alreadySent = NotificationLog::query()->where('notification_id', $notification->id)
            ->where('status', 'sent')->pluck('user_device_id')->all();
        $devices = UserDevice::query()->where('user_id', $notification->user_id)
            ->whereNotIn('id', $alreadySent)->get();

        if (! $fcm->isConfigured()) {
            foreach ($devices as $device) {
                $this->log($notification, $device, 'skipped', error: 'fcm_not_configured');
            }

            return;
        }

        $message = $builder->build($notification);
        $retry = false;
        foreach ($devices as $device) {
            $result = $fcm->send($device->fcm_token, $message);
            if ($result->success) {
                $this->log($notification, $device, 'sent', messageId: $result->messageId);

                continue;
            }
            $this->log($notification, $result->unregistered ? null : $device, 'failed', error: $result->error);
            if ($result->unregistered) {
                UserDevice::query()->whereKey($device->id)->where('user_id', $notification->user_id)
                    ->where('token_hash', $device->token_hash)->delete();
            } elseif ($result->retryable) {
                $retry = true;
            }
        }

        if ($retry && $this->attempts() < $this->tries) {
            $this->release($this->backoff[$this->attempts() - 1] ?? 300);
        }
    }

    private function log(UserNotification $n, ?UserDevice $device, string $status, ?string $messageId = null, ?string $error = null): void
    {
        NotificationLog::query()->create([
            'notification_id' => $n->id,
            'user_device_id' => $device?->id,
            'channel' => 'fcm',
            'status' => $status,
            'provider_message_id' => $messageId ? mb_substr($messageId, 0, 191) : null,
            'error' => $error ? mb_substr($error, 0, 500) : null,
            'attempted_at' => now(),
        ]);
    }
}
