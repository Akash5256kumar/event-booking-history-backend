<?php

namespace App\Jobs\Sync;

use App\Data\EmailHistoryRange;
use App\Enums\AccountStatus;
use App\Integrations\Email\Exceptions\ReauthRequiredException;
use App\Models\ConnectedAccount;
use App\Services\Accounts\HistoryImportTracker;
use App\Services\Ingestion\EmailIngestionService;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;

/** Fetch + store + pre-filter one provider message. Idempotent per (account, message id). */
class ProcessEmailMessage implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable;

    public int $tries = 4;

    public function __construct(
        public readonly int $accountId,
        public readonly string $messageId,
        public readonly ?int $syncLogId = null,
        public readonly ?EmailHistoryRange $history = null,
    ) {}

    /** @return list<int> */
    public function backoff(): array
    {
        return [30, 120, 600];
    }

    public function handle(EmailIngestionService $ingestion, HistoryImportTracker $tracker): void
    {
        $this->ingest($ingestion);

        // A history import counts each listed message once it is settled, whatever the outcome.
        if ($this->history !== null) {
            $tracker->messageChecked($this->syncLogId);
        }
    }

    public function failed(): void
    {
        if ($this->history !== null) {
            app(HistoryImportTracker::class)->messageChecked($this->syncLogId);
        }
    }

    private function ingest(EmailIngestionService $ingestion): void
    {
        $account = ConnectedAccount::query()->with('credential')->find($this->accountId);
        if ($account === null || $account->cursor_established_at === null
            || ! in_array($account->status, [AccountStatus::Active, AccountStatus::Error, AccountStatus::Paused], true)) {
            return;
        }

        $history = $this->history ?? null;
        if ($history !== null && ! $account->canSync()) {
            return;
        }

        try {
            $ingestion->ingest($account, $this->messageId, $this->syncLogId, $history);
        } catch (ReauthRequiredException) {
            // Account flagged; the message will be picked up again after reconnecting
            // only if still within the cursor window — nothing to retry here.
        }
    }
}
