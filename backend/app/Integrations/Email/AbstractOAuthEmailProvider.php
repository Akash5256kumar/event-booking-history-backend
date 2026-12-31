<?php

namespace App\Integrations\Email;

use App\Contracts\EmailProviderInterface;
use App\Enums\AccountStatus;
use App\Events\Accounts\AccountReauthRequired;
use App\Integrations\Email\Exceptions\OAuthCallbackException;
use App\Integrations\Email\Exceptions\ProviderException;
use App\Integrations\Email\Exceptions\ReauthRequiredException;
use App\Integrations\Email\OAuth\OAuthStateStore;
use App\Jobs\Sync\SyncConnectedAccount;
use App\Models\ConnectedAccount;
use App\Models\IntegrationCredential;
use App\Models\User;
use App\Services\Accounts\ConnectedAccountRegistrar;
use Carbon\CarbonImmutable;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Throwable;

/**
 * Shared OAuth 2.0 (authorization code + PKCE) plumbing, token refresh and authenticated
 * requests for the real Gmail / Outlook / Zoho adapters. Tokens are never logged.
 */
abstract class AbstractOAuthEmailProvider implements EmailProviderInterface
{
    public function __construct(
        protected OAuthStateStore $states,
        protected ConnectedAccountRegistrar $registrar,
    ) {}

    abstract protected function authorizeEndpoint(): string;

    abstract protected function tokenEndpoint(): string;

    /** @return array{client_id: string|null, client_secret: string|null, redirect: string|null} */
    abstract protected function credentials(): array;

    /** @return list<string> */
    abstract protected function scopes(): array;

    /** Provider-specific query parameters for the consent screen. */
    abstract protected function extraAuthorizeParams(?ConnectedAccount $reconnect): array;

    /**
     * Identify the mailbox. May also return `initial_cursor` when the same call yields it (Gmail).
     *
     * @return array{external_id: string, email: string, display_name: string|null, initial_cursor?: string|null}
     */
    abstract protected function fetchIdentity(string $accessToken, array $tokens): array;

    abstract protected function cursorType(): string;

    /** Scheme sent in the Authorization header with the access token. */
    protected function authorizationScheme(): string
    {
        return 'Bearer';
    }

    public function commitCursor(ConnectedAccount $account, string $cursor): void
    {
        $account->storeCursor($this->cursorType(), $cursor);
    }

    /** Capture the initial cursor without importing anything (spec §3). */
    abstract protected function captureInitialCursor(ConnectedAccount $account): string;

    public function isConfigured(): bool
    {
        $c = $this->credentials();

        return filled($c['client_id']) && filled($c['client_secret']) && filled($c['redirect']);
    }

    public function authorize(User $user, ?ConnectedAccount $reconnect = null): array
    {
        $creds = $this->credentials();
        $state = $this->states->create($user->id, $this->key(), $reconnect?->id);

        $params = array_merge([
            'client_id' => $creds['client_id'],
            'redirect_uri' => $creds['redirect'],
            'response_type' => 'code',
            'scope' => implode(' ', $this->scopes()),
            'state' => $state['state'],
            'code_challenge' => OAuthStateStore::codeChallenge($state['code_verifier']),
            'code_challenge_method' => 'S256',
        ], $this->extraAuthorizeParams($reconnect));

        return [
            'authorization_url' => $this->authorizeEndpoint().'?'.http_build_query($params, '', '&', PHP_QUERY_RFC3986),
            'state' => $state['state'],
            'expires_at' => $state['expires_at']->toIso8601String(),
        ];
    }

    public function handleCallback(string $code, string $state): ConnectedAccount
    {
        $data = $this->states->pull($state);
        if ($data === null || $data['provider'] !== $this->key()) {
            throw new OAuthCallbackException('invalid_state', 'The authorization request expired. Please try again.');
        }

        $tokens = $this->exchangeCode($code, $data['code_verifier']);

        return $this->completeConnection($data['user_id'], $tokens, $data['reconnect_account_id']);
    }

    /**
     * Providers with optional consent checkboxes (Google) override this to reject tokens that
     * lack mailbox read access, so the person hears "tick Gmail access" instead of a vague failure.
     *
     * @param  array<string, mixed>  $tokens
     */
    protected function assertMailboxAccessGranted(array $tokens): void {}

    /**
     * Store the mailbox for exchanged tokens: identity, credentials, the initial cursor and push subscription.
     *
     * @param  array{access_token: string, refresh_token?: string|null, expires_in?: int|null, scope?: string|null, token_type?: string|null, id_token?: string|null}  $tokens
     */
    protected function completeConnection(int $userId, array $tokens, ?int $reconnectAccountId = null): ConnectedAccount
    {
        $this->assertMailboxAccessGranted($tokens);
        $establishedAt = CarbonImmutable::now();
        $identity = $this->fetchIdentity($tokens['access_token'], $tokens);

        $account = $this->registrar->register($userId, $this->key(), $identity, $tokens, $reconnectAccountId);

        // Spec §3: the cursor is recorded BEFORE any change is processed. A reconnect that still
        // holds a cursor keeps it (resumes incremental sync; no back-fill either way).
        if ($account->cursors()->where('cursor_type', $this->cursorType())->doesntExist()) {
            if (filled($identity['initial_cursor'] ?? null)) {
                $account->storeCursor($this->cursorType(), (string) $identity['initial_cursor'], $establishedAt);
            } else {
                $account->storeCursor($this->cursorType(), $this->captureInitialCursor($account), $establishedAt);
            }
        }

        try {
            $this->renewSubscription($account);
        } catch (Throwable $e) {
            // Push notifications are an optimisation; the scheduled fallback poll covers gaps.
            Log::warning('email.subscription_failed', ['provider' => $this->key(), 'account_id' => $account->id, 'error' => $e::class]);
        }

        // First incremental sync right away, so the mailbox shows "Last sync" within seconds
        // instead of waiting for the next scheduled poll.
        try {
            SyncConnectedAccount::dispatch($account->id, 'initial');
        } catch (Throwable $e) {
            // Never fail the connection over it: the scheduled poll retries.
            report($e);
        }

        return $account->refresh();
    }

    public function refreshToken(ConnectedAccount $account): array
    {
        $credential = $this->credential($account);
        if (blank($credential->refresh_token)) {
            $this->markReauthRequired($account, 'missing_refresh_token');
        }

        $creds = $this->credentials();
        $response = $this->send(fn () => $this->http()->asForm()->post($this->tokenEndpoint(), array_filter([
            'grant_type' => 'refresh_token',
            'refresh_token' => $credential->refresh_token,
            'client_id' => $creds['client_id'],
            'client_secret' => $creds['client_secret'],
            'scope' => $this->key() === 'outlook' ? implode(' ', $this->scopes()) : null,
        ])));

        // Zoho reports refresh errors with HTTP 200 and no access token.
        if ($response->failed() || blank($response->json('access_token'))) {
            $error = (string) $response->json('error');
            if (in_array($error, ['invalid_grant', 'unauthorized_client', 'interaction_required', 'consent_required', 'invalid_code'], true)) {
                $this->markReauthRequired($account, $error);
            }
            throw new ProviderException('token_refresh_failed', $response->status(), $error ?: null);
        }

        $credential->forceFill([
            'access_token' => (string) $response->json('access_token'),
            'refresh_token' => $response->json('refresh_token') ?: $credential->refresh_token,
            'expires_at' => $response->json('expires_in') ? now()->addSeconds((int) $response->json('expires_in')) : null,
        ])->save();

        return ['access_token' => $credential->access_token, 'expires_at' => $credential->expires_at?->toIso8601String()];
    }

    /**
     * Authenticated request: refreshes an expiring token first, retries once after a 401, and
     * flags the account `reauth_required` when the provider still rejects it.
     *
     * @param  array<string, mixed>  $options  `query`, `json` or `headers`
     */
    protected function api(ConnectedAccount $account, string $method, string $url, array $options = []): Response
    {
        $credential = $this->credential($account);
        if ($credential->isExpired()) {
            $this->refreshToken($account);
        }

        $response = $this->authorizedRequest($account, $method, $url, $options);
        if ($response->status() === 401) {
            $this->refreshToken($account);
            $response = $this->authorizedRequest($account, $method, $url, $options);
            if ($response->status() === 401) {
                $this->markReauthRequired($account, 'unauthorized');
            }
        }

        return $response;
    }

    protected function authorizedRequest(ConnectedAccount $account, string $method, string $url, array $options): Response
    {
        $request = $this->http()->withToken($this->credential($account)->access_token, $this->authorizationScheme())->withHeaders($options['headers'] ?? []);

        return $this->send(fn () => match (strtoupper($method)) {
            'GET' => empty($options['query']) ? $request->get($url) : $request->get($url, $options['query']),
            'POST' => $request->post($url, $options['json'] ?? []),
            'PATCH' => $request->patch($url, $options['json'] ?? []),
            'DELETE' => $request->delete($url),
            default => throw new ProviderException('unsupported_method'),
        });
    }

    /** Throws a sanitised exception for any non-success response. */
    protected function ensureOk(Response $response, string $operation): Response
    {
        if ($response->failed()) {
            throw new ProviderException($operation.'_failed', $response->status(), $this->providerErrorCode($response));
        }

        return $response;
    }

    protected function providerErrorCode(Response $response): ?string
    {
        $code = $response->json('error.code') ?? $response->json('error.status') ?? $response->json('error');

        return is_string($code) ? substr($code, 0, 60) : null;
    }

    /** @return array{access_token: string, refresh_token: string|null, expires_in: int|null, scope: string|null, token_type: string|null, id_token: string|null} */
    /**
     * Exchange an authorization code for tokens. A code issued to a mobile app by Google Sign-In
     * has no PKCE verifier and is redeemed with an empty redirect URI.
     */
    protected function exchangeCode(string $code, ?string $verifier, ?string $redirectUri = null): array
    {
        $creds = $this->credentials();
        $params = array_filter([
            'grant_type' => 'authorization_code',
            'code' => $code,
            'redirect_uri' => $redirectUri ?? $creds['redirect'],
            'client_id' => $creds['client_id'],
            'client_secret' => $creds['client_secret'],
            'code_verifier' => $verifier,
            'scope' => $this->key() === 'outlook' ? implode(' ', $this->scopes()) : null,
        ], fn ($value) => $value !== null);
        $response = $this->send(fn () => $this->http()->asForm()->post($this->tokenEndpoint(), $params));

        if ($response->failed() || blank($response->json('access_token'))) {
            Log::warning('email.oauth_exchange_failed', ['provider' => $this->key(), 'status' => $response->status(), 'error' => $response->json('error')]);
            throw new OAuthCallbackException('token_exchange_failed', 'Could not complete sign-in with the provider.');
        }

        return [
            'access_token' => (string) $response->json('access_token'),
            'refresh_token' => $response->json('refresh_token'),
            'expires_in' => $response->json('expires_in') !== null ? (int) $response->json('expires_in') : null,
            'scope' => $response->json('scope'),
            'token_type' => $response->json('token_type'),
            'id_token' => $response->json('id_token'),
        ];
    }

    protected function markReauthRequired(ConnectedAccount $account, string $reason): never
    {
        if ($account->status !== AccountStatus::ReauthRequired) {
            $account->forceFill([
                'status' => AccountStatus::ReauthRequired,
                'last_sync_status' => 'failed',
                'last_sync_message' => 'Access was revoked or expired. Please reconnect this account.',
                'last_error_at' => now(),
            ])->save();
            Log::notice('email.reauth_required', ['provider' => $this->key(), 'account_id' => $account->id, 'reason' => $reason]);
            AccountReauthRequired::dispatch($account, $reason);
        }

        throw new ReauthRequiredException('reauth_required', 401, $reason);
    }

    protected function credential(ConnectedAccount $account): IntegrationCredential
    {
        $account->loadMissing('credential');
        if ($account->credential === null) {
            $this->markReauthRequired($account, 'missing_credentials');
        }

        return $account->credential;
    }

    protected function http(): PendingRequest
    {
        return Http::acceptJson()->withoutRedirecting()->timeout((int) config('integrations.http_timeout', 30));
    }

    /** @param  callable(): Response  $call */
    protected function send(callable $call): Response
    {
        try {
            return $call();
        } catch (ConnectionException) {
            throw new ProviderException('connection_failed');
        }
    }

    /** Best-effort wrapper used by revoke(): never throws. */
    protected function quietly(callable $call, string $operation, ConnectedAccount $account): void
    {
        try {
            $call();
        } catch (Throwable $e) {
            Log::info('email.best_effort_failed', ['provider' => $this->key(), 'operation' => $operation, 'account_id' => $account->id, 'error' => $e::class]);
        }
    }

    protected function isAttachmentWanted(string $mime, int $size): bool
    {
        return $size <= (int) config('integrations.attachments.max_bytes')
            && in_array(strtolower($mime), config('integrations.attachments.mime_types', []), true);
    }
}
