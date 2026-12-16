<?php

namespace App\Services\Accounts;

use App\Enums\NotificationType;
use App\Enums\SyncStatus;
use App\Mail\HistoryImportCompleted;
use App\Models\SourceRecord;
use App\Models\SyncLog;
use App\Models\User;
use App\Services\Notifications\NotificationService;
use Illuminate\Support\Facades\Mail;
use Throwable;

/**
 * Tells the user when an email history import has fully finished: every listed message was
 * checked and every booking email it queued went through AI extraction. Notifies once per run.
 */
class HistoryImportTracker
{
    public function __construct(private readonly NotificationService $notifications) {}

    /** Records that one listed message finished (stored, skipped or given up on). */
    public function messageChecked(?int $syncLogId): void
    {
        if ($syncLogId === null) {
            return;
        }

        SyncLog::query()->whereKey($syncLogId)->increment('messages_checked');
        $this->completeIfDone($syncLogId);
    }

    public function completeIfDone(?int $syncLogId): void
    {
        $log = $syncLogId === null ? null : SyncLog::query()->find($syncLogId);
        if ($log === null || $log->trigger !== 'history' || $log->status !== SyncStatus::Success || $log->completed_at !== null) {
            return;
        }

        $pending = SourceRecord::query()->where('sync_log_id', $log->id)->whereIn('status', ['pending', 'processing'])->exists();
        if ($log->messages_checked < $log->messages_seen || $pending) {
            return;
        }

        // Only the worker that claims the row sends the notification.
        if (SyncLog::query()->whereKey($log->id)->whereNull('completed_at')->update(['completed_at' => now()]) !== 1) {
            return;
        }

        $this->notify($log->refresh());
    }

    private function notify(SyncLog $log): void
    {
        $user = User::query()->find($log->user_id);
        if ($user === null) {
            return;
        }

        $email = $log->connectedAccount?->email;
        $found = match ($log->bookings_created) {
            0 => 'We did not find any new bookings in these emails.',
            1 => '1 new booking was added to your account.',
            default => "{$log->bookings_created} new bookings were added to your account.",
        };
        $title = 'Your email history is ready';
        $body = 'We finished checking your emails'.($email ? " in {$email}" : '').". {$found}";

        $notification = $this->notifications->send(
            $user,
            NotificationType::HistoryImportCompleted->value,
            $title,
            $body,
            ['route' => '/bookings', 'account_id' => $log->connected_account_id],
            "history_import_completed:{$log->id}",
        );

        if ($notification === null) {
            return; // the user turned this notification off
        }

        try {
            Mail::to($user->email)->send(new HistoryImportCompleted($user->name, $body));
        } catch (Throwable $error) {
            report($error);
        }
    }
}
