<?php

namespace App\Jobs\Sync;

use App\Data\EmailHistoryRange;
use App\Models\ConnectedAccount;
use App\Services\Accounts\AccountSyncService;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldBeUniqueUntilProcessing;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\Middleware\WithoutOverlapping;

/**
 * Incremental sync of one connected account. Unique per account while queued (webhook bursts
 * collapse into one job) and never runs concurrently for the same account. The unique lock is
 * released when processing starts so a notification arriving mid-sync still schedules a follow-up.
 */
class SyncConnectedAccount implements ShouldBeUniqueUntilProcessing, ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable;

    public int $tries = 5;

    public int $uniqueFor = 300;

    public function __construct(
        public readonly int $accountId,
        public readonly string $trigger = 'manual',
        public readonly ?EmailHistoryRange $history = null,
    ) {}

    public function uniqueId(): string
    {
        $history = $this->history ?? null;

        return $history === null
            ? (string) $this->accountId
            : implode(':', [$this->accountId, 'history', $history->start->timestamp, $history->endExclusive->timestamp]);
    }

    /** @return list<int> */
    public function backoff(): array
    {
        return [10, 60, 300, 900];
    }

    public function middleware(): array
    {
        return [(new WithoutOverlapping('sync-account:'.$this->accountId))->releaseAfter(15)->expireAfter(900)];
    }

    public function handle(AccountSyncService $sync): void
    {
        $account = ConnectedAccount::query()->with('credential')->find($this->accountId);
        if ($account !== null) {
            $sync->sync($account, $this->trigger, $this->history ?? null);
        }
    }
}
