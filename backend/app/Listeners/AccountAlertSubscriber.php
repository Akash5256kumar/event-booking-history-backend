<?php

namespace App\Listeners;

use App\Events\Accounts\AccountReauthRequired;
use App\Events\Accounts\AccountSyncFailed;
use App\Models\ConnectedAccount;
use App\Models\User;
use App\Services\Notifications\NotificationService;
use Illuminate\Events\Dispatcher;

/** Turns connected-account problems into user notifications (deduped per account per day). */
class AccountAlertSubscriber
{
    public function __construct(private readonly NotificationService $notifications) {}

    public function onSyncFailed(AccountSyncFailed $event): void
    {
        $account = $event->account;
        $user = User::query()->find($account->user_id);
        if (! $user) {
            return;
        }
        $this->notifications->send(
            $user,
            'sync_failed',
            'Sync failed for '.$this->label($account),
            'We could not check this account for new bookings. We will retry automatically.',
            ['route' => "/accounts/{$account->id}", 'account_id' => $account->id],
            "sync_failed:{$account->id}:".now()->toDateString(),
        );
    }

    public function onReauthRequired(AccountReauthRequired $event): void
    {
        $account = $event->account;
        $user = User::query()->find($account->user_id);
        if (! $user) {
            return;
        }
        $this->notifications->send(
            $user,
            'account_reauth_required',
            'Reconnect '.$this->label($account),
            $account->provider === 'google_calendar'
                ? 'Access to your calendar has expired. Reconnect it to keep it in sync.'
                : 'Access to this account has expired. Reconnect it to keep receiving booking updates.',
            ['route' => $account->provider === 'google_calendar' ? '/calendars' : "/accounts/{$account->id}", 'account_id' => $account->id],
            "account_reauth_required:{$account->id}:".now()->toDateString(),
        );
    }

    public function subscribe(Dispatcher $events): array
    {
        return [
            AccountSyncFailed::class => 'onSyncFailed',
            AccountReauthRequired::class => 'onReauthRequired',
        ];
    }

    private function label(ConnectedAccount $account): string
    {
        $provider = match ($account->provider) {
            'gmail' => 'Gmail', 'outlook' => 'Outlook', 'zoho' => 'Zoho Mail', 'google_calendar' => 'Google Calendar', default => 'your account',
        };

        return $account->email ? "{$provider} ({$account->email})" : $provider;
    }
}
