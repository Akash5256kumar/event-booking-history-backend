<?php

namespace App\Events\Accounts;

use App\Models\ConnectedAccount;
use Illuminate\Foundation\Events\Dispatchable;

/** Fired by the integrations module; the notifications module turns it into a push. */
class AccountReauthRequired
{
    use Dispatchable;

    public function __construct(
        public readonly ConnectedAccount $account,
        public readonly ?string $reason = null,
    ) {}
}
