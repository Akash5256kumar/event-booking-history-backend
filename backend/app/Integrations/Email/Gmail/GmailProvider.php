<?php

namespace App\Integrations\Email\Gmail;

use App\Data\EmailHistoryRange;
use App\Data\NormalizedMessage;
use App\Integrations\Email\AbstractOAuthEmailProvider;
use App\Integrations\Email\Exceptions\OAuthCallbackException;
use App\Integrations\Email\Support\Base64Url;
use App\Models\ConnectedAccount;
use App\Models\IntegrationSyncCursor;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Http;

/** Gmail REST API adapter (spec §10). Read-only scope; history-based incremental sync. */
class GmailProvider extends AbstractOAuthEmailProvider
{
    public const READ_SCOPE = 'https://www.googleapis.com/auth/gmail.readonly';

    /** @var array<string, array> per-instance cache of fetched message resources */
    private array $messages = [];

    public function key(): string
    {
        return 'gmail';
    }

    protected function authorizeEndpoint(): string
    {
        return config('integrations.gmail.authorize_url');
    }

    protected function tokenEndpoint(): string
    {
        return config('integrations.gmail.token_url');
    }

    protected function credentials(): array
    {
        return [
            'client_id' => config('services.google.client_id'),
            'client_secret' => config('services.google.client_secret'),
            'redirect' => config('services.google.redirect'),
        ];
    }

    /**
     * Connect the mailbox from a server auth code that Google Sign-In issued on the device,
     * so a person who signs in with Google can grant Gmail access in the same step.
     */
    public function connectWithServerAuthCode(User $user, string $code): ConnectedAccount
    {
        return $this->completeConnection($user->id, $this->exchangeCode($code, null, ''));
    }

    /** Google lets people untick "Read your email"; without it the mailbox cannot be synced. */
    protected function assertMailboxAccessGranted(array $tokens): void
    {
        if (! isset($tokens['scope'])) {
            return; // Google always lists granted scopes; nothing to judge without them.
        }
        $granted = preg_split('/\s+/', (string) $tokens['scope']) ?: [];
        if (! in_array(self::READ_SCOPE, $granted, true)) {
            throw new OAuthCallbackException('scope_missing', 'Gmail read access was not granted.');
        }
    }

    protected function scopes(): array
    {
        return config('integrations.gmail.scopes');
    }

    protected function cursorType(): string
    {
        return IntegrationSyncCursor::GMAIL_HISTORY_ID;
    }

    protected function extraAuthorizeParams(?ConnectedAccount $reconnect): array
    {
        return array_filter([
            'access_type' => 'offline',
            'prompt' => 'consent',
            'include_granted_scopes' => 'true',
            'login_hint' => $reconnect?->email,
        ]);
    }

    protected function fetchIdentity(string $accessToken, array $tokens): array
    {
        $response = $this->send(fn () => $this->http()->withToken($accessToken)->get($this->url('/profile')));
        if ($response->failed() || blank($response->json('emailAddress'))) {
            throw new OAuthCallbackException('profile_failed', 'Could not read the Gmail profile.');
        }

        $claims = $this->idTokenClaims($tokens['id_token'] ?? null);

        return [
            // `sub` is stable even if the address changes; fall back to the address.
            'external_id' => (string) ($claims['sub'] ?? strtolower($response->json('emailAddress'))),
            'email' => (string) $response->json('emailAddress'),
            'display_name' => $claims['name'] ?? null,
            'initial_cursor' => (string) $response->json('historyId'),
        ];
    }

    protected function captureInitialCursor(ConnectedAccount $account): string
    {
        return (string) $this->ensureOk($this->api($account, 'GET', $this->url('/profile')), 'profile')->json('historyId');
    }

    public function fetchChanges(ConnectedAccount $account): array
    {
        $cursor = $account->cursor($this->cursorType());
        if ($cursor === null) {
            $value = $this->captureInitialCursor($account);
            $account->storeCursor($this->cursorType(), $value, now());

            return ['message_ids' => [], 'cursor' => $value, 'cursor_reset' => true];
        }

        $ids = [];
        $latest = $cursor->cursor_value;
        $pageToken = null;
        do {
            $response = $this->api($account, 'GET', $this->url('/history'), ['query' => array_filter([
                'startHistoryId' => $cursor->cursor_value,
                'historyTypes' => 'messageAdded',
                'labelId' => 'INBOX',
                'maxResults' => 500,
                'pageToken' => $pageToken,
            ])]);

            if ($response->status() === 404) {
                // Stale/expired historyId: jump to "now" and never back-fill (spec §10).
                $value = $this->captureInitialCursor($account);
                $account->storeCursor($this->cursorType(), $value);

                return ['message_ids' => [], 'cursor' => $value, 'cursor_reset' => true];
            }
            $this->ensureOk($response, 'history_list');

            foreach ($response->json('history', []) as $entry) {
                foreach ($entry['messagesAdded'] ?? [] as $added) {
                    $labels = $added['message']['labelIds'] ?? [];
                    if (isset($added['message']['id']) && ! array_intersect($labels, ['DRAFT', 'SENT', 'SPAM'])) {
                        $ids[$added['message']['id']] = true;
                    }
                }
            }
            $latest = (string) ($response->json('historyId') ?? $latest);
            $pageToken = $response->json('nextPageToken');
        } while ($pageToken);

        return ['message_ids' => array_keys($ids), 'cursor' => $latest, 'cursor_reset' => false];
    }

    public function fetchHistory(ConnectedAccount $account, EmailHistoryRange $range): iterable
    {
        $pageToken = null;
        do {
            $response = $this->ensureOk($this->api($account, 'GET', $this->url('/messages'), ['query' => array_filter([
                'labelIds' => 'INBOX',
                'q' => sprintf('after:%d before:%d', $range->start->timestamp, $range->endExclusive->timestamp),
                'maxResults' => 500,
                'pageToken' => $pageToken,
            ])]), 'messages_list');

            foreach ($response->json('messages', []) as $message) {
                if (isset($message['id'])) {
                    yield (string) $message['id'];
                }
            }
            $pageToken = $response->json('nextPageToken');
        } while ($pageToken);
    }

    public function fetchMessage(ConnectedAccount $account, string $messageId): NormalizedMessage
    {
        return (new GmailMessageParser)->parse($this->rawMessage($account, $messageId));
    }

    /**
     * Downloads PDF/image attachments within the configured size limit only.
     *
     * @return list<array{filename: string, mime_type: string, size: int, content: string}>
     */
    public function fetchAttachments(ConnectedAccount $account, string $messageId): array
    {
        $message = (new GmailMessageParser)->parse($this->rawMessage($account, $messageId));
        $out = [];
        foreach ($message->attachments as $meta) {
            if (! $this->isAttachmentWanted($meta['mime_type'], $meta['size'])) {
                continue;
            }
            if (isset($meta['data'])) {
                $content = Base64Url::decode($meta['data']);
            } else {
                $response = $this->ensureOk($this->api($account, 'GET', $this->url('/messages/'.rawurlencode($messageId).'/attachments/'.rawurlencode($meta['id']))), 'attachment_get');
                $content = Base64Url::decode((string) $response->json('data'));
            }
            if (strlen($content) > (int) config('integrations.attachments.max_bytes')) {
                continue;
            }
            $out[] = ['filename' => $meta['filename'], 'mime_type' => $meta['mime_type'], 'size' => strlen($content), 'content' => $content];
        }

        return $out;
    }

    public function renewSubscription(ConnectedAccount $account): array
    {
        $topic = config('services.google.pubsub_topic');
        if (blank($topic)) {
            return ['expires_at' => null];
        }

        $response = $this->ensureOk($this->api($account, 'POST', $this->url('/watch'), ['json' => [
            'topicName' => $topic,
            'labelIds' => ['INBOX'],
            'labelFilterBehavior' => 'include',
        ]]), 'watch');

        $expiresAt = $response->json('expiration') ? CarbonImmutable::createFromTimestampMs((int) $response->json('expiration')) : null;
        $account->subscriptions()->updateOrCreate(['provider' => 'gmail'], [
            'resource' => 'INBOX',
            'provider_subscription_id' => $topic,
            'status' => 'active',
            'expires_at' => $expiresAt,
            'last_renewed_at' => now(),
        ]);

        return ['expires_at' => $expiresAt?->toIso8601String()];
    }

    public function revoke(ConnectedAccount $account): void
    {
        $account->loadMissing('credential');
        $credential = $account->credential;
        if ($credential === null) {
            return;
        }
        $this->quietly(fn () => $this->api($account, 'POST', $this->url('/stop')), 'stop_watch', $account);
        $token = $credential->refresh_token ?: $credential->access_token;
        $this->quietly(fn () => Http::asForm()->timeout(10)->post(config('integrations.gmail.revoke_url'), ['token' => $token]), 'revoke', $account);
    }

    private function rawMessage(ConnectedAccount $account, string $messageId): array
    {
        return $this->messages[$account->id.':'.$messageId] ??= $this->ensureOk(
            $this->api($account, 'GET', $this->url('/messages/'.rawurlencode($messageId)), ['query' => ['format' => 'full']]),
            'message_get',
        )->json();
    }

    private function url(string $path): string
    {
        return rtrim(config('integrations.gmail.api_base'), '/').$path;
    }

    /** Claims of the id_token received directly from Google's token endpoint over TLS. */
    private function idTokenClaims(?string $idToken): array
    {
        $parts = explode('.', (string) $idToken);
        if (count($parts) !== 3) {
            return [];
        }

        return json_decode(Base64Url::decode($parts[1]), true) ?: [];
    }
}
