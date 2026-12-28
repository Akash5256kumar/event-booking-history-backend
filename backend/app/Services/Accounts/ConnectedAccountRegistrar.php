<?php

namespace App\Services\Accounts;

use App\Enums\AccountStatus;
use App\Integrations\Email\Exceptions\OAuthCallbackException;
use App\Models\ConnectedAccount;
use App\Models\IntegrationProvider;
use App\Models\User;
use App\Support\AuditLogger;
use Illuminate\Support\Facades\DB;

/**
 * Creates or re-activates a connected account after a successful OAuth exchange and stores
 * its (encrypted) credentials. Enforces "one external mailbox ↔ one user".
 */
class ConnectedAccountRegistrar
{
    /**
     * @param  array{external_id: string, email: string, display_name: string|null, metadata?: array<string, mixed>|null}  $identity
     * @param  array{access_token: string, refresh_token?: string|null, expires_in?: int|null, scope?: string|null, token_type?: string|null}  $tokens
     */
    public function register(int $userId, string $provider, array $identity, array $tokens, ?int $reconnectAccountId = null, bool $sandbox = false): ConnectedAccount
    {
        $user = User::query()->findOrFail($userId);

        $takenByOther = ConnectedAccount::query()
            ->where('provider', $provider)
            ->where('external_account_id', $identity['external_id'])
            ->where('user_id', '!=', $userId)
            ->where('status', '!=', AccountStatus::Disconnected->value)
            ->exists();
        if ($takenByOther) {
            throw new OAuthCallbackException('conflict', 'This mailbox is already connected to another account.');
        }

        return DB::transaction(function () use ($user, $provider, $identity, $tokens, $reconnectAccountId, $sandbox) {
            if ($reconnectAccountId !== null) {
                $account = $user->connectedAccounts()->whereKey($reconnectAccountId)->first()
                    ?? throw new OAuthCallbackException('invalid_state');
                if ($account->external_account_id !== $identity['external_id']) {
                    throw new OAuthCallbackException('account_mismatch', 'A different mailbox was selected than the one being reconnected.');
                }
            } else {
                $account = $user->connectedAccounts()->firstOrNew([
                    'provider' => $provider,
                    'external_account_id' => $identity['external_id'],
                ]);
            }

            $fresh = ! $account->exists || $account->status === AccountStatus::Disconnected;
            $scopes = isset($tokens['scope']) ? array_values(array_filter(preg_split('/[\s,]+/', (string) $tokens['scope']) ?: [])) : null;

            $account->forceFill([
                'integration_provider_id' => $this->providerId($provider),
                'email' => strtolower($identity['email']),
                'display_name' => $identity['display_name'] ?? $account->display_name,
                'status' => AccountStatus::Active,
                'sync_enabled' => true,
                'is_sandbox' => $sandbox,
                'scopes' => $scopes ?? $account->scopes,
                'provider_metadata' => $identity['metadata'] ?? $account->provider_metadata,
                'consecutive_failures' => 0,
                'last_sync_message' => null,
            ]);
            if ($fresh) {
                $account->connected_at = now();
                $account->cursor_established_at = null; // a new cursor is captured right after this
            }
            $account->save();

            $credential = $account->credential()->firstOrNew();
            $credential->forceFill([
                'access_token' => $tokens['access_token'],
                // Google omits refresh_token on some re-consents; keep the existing one then.
                'refresh_token' => $tokens['refresh_token'] ?? $credential->refresh_token,
                'token_type' => $tokens['token_type'] ?? 'Bearer',
                'expires_at' => isset($tokens['expires_in']) ? now()->addSeconds((int) $tokens['expires_in']) : null,
                'scopes' => $scopes,
            ])->save();

            AuditLogger::log($fresh ? 'connected_account.connected' : 'connected_account.reconnected', $user, $account, ['provider' => $provider]);

            return $account->setRelation('credential', $credential);
        });
    }

    private function providerId(string $key): int
    {
        return IntegrationProvider::query()->firstOrCreate(
            ['key' => $key],
            ['name' => match ($key) {
                'gmail' => 'Gmail',
                'zoho' => 'Zoho Mail',
                default => 'Microsoft Outlook',
            }, 'type' => 'email'],
        )->id;
    }
}
