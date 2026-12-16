<?php

namespace App\Services\Accounts;

use App\Data\EmailHistoryRange;
use App\Enums\AccountStatus;
use App\Enums\SyncStatus;
use App\Events\Accounts\AccountSyncFailed;
use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Email\Exceptions\ProviderException;
use App\Integrations\Email\Exceptions\ReauthRequiredException;
use App\Jobs\Sync\ProcessEmailMessage;
use App\Models\ConnectedAccount;
use App\Models\SyncLog;
use Illuminate\Support\Facades\Log;
use Throwable;

/** Runs one incremental sync for an account and records it in sync_logs. */
class AccountSyncService
{
    public function __construct(
        private readonly EmailProviderManager $providers,
        private readonly HistoryImportTracker $historyTracker,
    ) {}

    /** @return SyncLog|null null when the account is not syncable (paused/disconnected/reauth) */
    public function sync(ConnectedAccount $account, string $trigger, ?EmailHistoryRange $history = null): ?SyncLog
    {
        if (! $account->canSync() || ($history !== null && $account->cursor_established_at === null)) {
            return null;
        }

        $log = SyncLog::query()->create([
            'user_id' => $account->user_id,
            'connected_account_id' => $account->id,
            'provider' => $account->provider,
            'trigger' => $trigger,
            'status' => SyncStatus::Running,
            'started_at' => now(),
        ]);

        try {
            $provider = $this->providers->forAccount($account);
            $changes = $history === null ? $provider->fetchChanges($account) : null;
            $seen = 0;
            foreach ($changes['message_ids'] ?? $provider->fetchHistory($account, $history) as $messageId) {
                ProcessEmailMessage::dispatch($account->id, (string) $messageId, $log->id, $history);
                $seen++;
            }
            if ($changes !== null && $changes['cursor'] !== null && ! $changes['cursor_reset']) {
                $provider->commitCursor($account, $changes['cursor']);
            }
        } catch (ReauthRequiredException $e) {
            $this->finishFailed($log, 'REAUTH_REQUIRED', 'Account needs to be reconnected.');

            return $log; // provider already flagged the account and fired AccountReauthRequired
        } catch (Throwable $e) {
            $this->finishFailed($log, 'SYNC_FAILED', $this->safeMessage($e));
            if ($history === null) {
                $this->recordFailure($account->refresh(), $this->safeMessage($e));
            }
            throw $e; // let the queue retry with backoff
        }

        $log->forceFill([
            'status' => SyncStatus::Success,
            'finished_at' => now(),
            'messages_seen' => $seen,
        ])->save();

        if ($history !== null) {
            $this->historyTracker->completeIfDone($log->id); // covers empty ranges and very fast queues

            return $log;
        }

        $account->refresh()->forceFill([
            'status' => $account->status === AccountStatus::Error ? AccountStatus::Active : $account->status,
            'last_synced_at' => now(),
            'last_sync_status' => 'success',
            'last_sync_message' => $changes['cursor_reset'] ? 'Sync position was refreshed.' : null,
            'consecutive_failures' => 0,
        ])->save();

        Log::info('email.sync_completed', ['account_id' => $account->id, 'trigger' => $trigger, 'seen' => count($changes['message_ids']), 'cursor_reset' => $changes['cursor_reset']]);

        return $log;
    }

    private function recordFailure(ConnectedAccount $account, string $message): void
    {
        $failures = $account->consecutive_failures + 1;
        $threshold = (int) config('integrations.sync.failure_alert_threshold', 3);

        $account->forceFill([
            'consecutive_failures' => $failures,
            'last_sync_status' => 'failed',
            'last_sync_message' => $message,
            'last_error_at' => now(),
            'status' => $failures >= $threshold && $account->status === AccountStatus::Active ? AccountStatus::Error : $account->status,
        ])->save();

        // Exactly once per failure streak.
        if ($failures === $threshold) {
            AccountSyncFailed::dispatch($account, $message);
        }
    }

    private function finishFailed(SyncLog $log, string $code, string $message): void
    {
        $log->forceFill(['status' => SyncStatus::Failed, 'finished_at' => now(), 'error_code' => $code, 'error_message' => $message])->save();
    }

    private function safeMessage(Throwable $e): string
    {
        return $e instanceof ProviderException
            ? 'Provider request failed ('.$e->getMessage().($e->httpStatus ? ', HTTP '.$e->httpStatus : '').').'
            : 'Unexpected sync error.';
    }
}
