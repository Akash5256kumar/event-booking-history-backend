<?php

namespace App\Integrations\Email\OAuth;

use Carbon\CarbonInterface;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Str;

/**
 * Short-lived OAuth `state` values (CSRF protection + PKCE verifier) kept in cache.
 *
 * @phpstan-type StateData array{user_id: int, provider: string, reconnect_account_id: int|null, code_verifier: string, sandbox: bool}
 */
class OAuthStateStore
{
    private const PREFIX = 'oauth_state:';

    /** @return array{state: string, code_verifier: string, expires_at: CarbonInterface} */
    public function create(int $userId, string $provider, ?int $reconnectAccountId = null, bool $sandbox = false): array
    {
        $state = Str::random(40);
        $verifier = Str::random(64);
        $expiresAt = now()->addMinutes((int) config('integrations.oauth_state_ttl_minutes', 10));

        Cache::put(self::PREFIX.$state, [
            'user_id' => $userId,
            'provider' => $provider,
            'reconnect_account_id' => $reconnectAccountId,
            'code_verifier' => $verifier,
            'sandbox' => $sandbox,
        ], $expiresAt);

        return ['state' => $state, 'code_verifier' => $verifier, 'expires_at' => $expiresAt];
    }

    /** Read without consuming (used to route the callback to the right provider). */
    public function peek(string $state): ?array
    {
        return $this->valid($state) ? Cache::get(self::PREFIX.$state) : null;
    }

    /** Read and consume: a state can complete exactly one authorization. */
    public function pull(string $state): ?array
    {
        return $this->valid($state)
            ? Cache::lock('consume:'.self::PREFIX.$state, 10)->block(3, fn () => Cache::pull(self::PREFIX.$state))
            : null;
    }

    public static function codeChallenge(string $verifier): string
    {
        return rtrim(strtr(base64_encode(hash('sha256', $verifier, true)), '+/', '-_'), '=');
    }

    private function valid(string $state): bool
    {
        return preg_match('/^[A-Za-z0-9]{40}$/', $state) === 1;
    }
}
