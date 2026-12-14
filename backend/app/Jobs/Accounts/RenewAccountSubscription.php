<?php

namespace App\Jobs\Accounts;

use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Email\Exceptions\ReauthRequiredException;
use App\Models\ConnectedAccount;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldBeUnique;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;

/** Renews (or recreates) the Gmail watch / Graph subscription of one account. */
class RenewAccountSubscription implements ShouldBeUnique, ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable;

    public int $tries = 3;

    public int $uniqueFor = 600;

    public function __construct(public readonly int $accountId) {}

    public function uniqueId(): string
    {
        return (string) $this->accountId;
    }

    /** @return list<int> */
    public function backoff(): array
    {
        return [60, 300];
    }

    public function handle(EmailProviderManager $providers): void
    {
        $account = ConnectedAccount::query()->with('credential')->find($this->accountId);
        if ($account === null || ! $account->canSync() || $account->is_sandbox) {
            return;
        }

        try {
            $providers->forAccount($account)->renewSubscription($account);
        } catch (ReauthRequiredException) {
            // Already flagged + event fired by the provider.
        }
    }
}
