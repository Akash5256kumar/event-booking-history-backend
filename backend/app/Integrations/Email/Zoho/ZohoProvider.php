<?php

namespace App\Integrations\Email\Zoho;

use App\Data\EmailHistoryRange;
use App\Data\NormalizedMessage;
use App\Integrations\Email\AbstractOAuthEmailProvider;
use App\Integrations\Email\Exceptions\OAuthCallbackException;
use App\Integrations\Email\Exceptions\ProviderException;
use App\Integrations\Email\Support\AddressParser;
use App\Integrations\Email\Support\HtmlText;
use App\Models\ConnectedAccount;
use App\Models\IntegrationSyncCursor;
use Carbon\CarbonImmutable;
use Generator;

/**
 * Zoho Mail REST adapter. Read-only scopes; Zoho offers no push notifications to third-party
 * apps, so new mail is found by the scheduled poll using the newest received time as cursor.
 * People live in different Zoho data centres (zoho.com, zoho.in, zoho.eu…): the one Zoho
 * reports on the callback is kept with the mailbox and used for every later token and API call.
 */
class ZohoProvider extends AbstractOAuthEmailProvider
{
    /** Accounts server for the current token request (callback or refresh). */
    private ?string $accountsServer = null;

    public function key(): string
    {
        return 'zoho';
    }

    /**
     * Use the data centre Zoho named on the OAuth callback. Only known Zoho accounts servers are
     * accepted, because the client secret is sent to this host when the code is exchanged.
     */
    public function useAccountsServer(?string $server): static
    {
        if (blank($server)) {
            $this->accountsServer = null;

            return $this;
        }

        $parts = parse_url((string) $server) ?: [];
        $host = strtolower((string) ($parts['host'] ?? ''));
        $valid = ($parts['scheme'] ?? null) === 'https'
            && in_array($host, config('integrations.zoho.accounts_hosts', []), true)
            && in_array($parts['path'] ?? '', ['', '/'], true)
            && array_intersect_key($parts, array_flip(['port', 'user', 'pass', 'query', 'fragment'])) === [];
        if (! $valid) {
            throw new OAuthCallbackException('invalid_data_center', 'Zoho returned an unknown data centre.');
        }
        $this->accountsServer = 'https://'.$host;

        return $this;
    }

    protected function authorizeEndpoint(): string
    {
        return rtrim(config('integrations.zoho.accounts_base'), '/').'/oauth/v2/auth';
    }

    protected function tokenEndpoint(): string
    {
        return ($this->accountsServer ?? rtrim(config('integrations.zoho.accounts_base'), '/')).'/oauth/v2/token';
    }

    protected function credentials(): array
    {
        return [
            'client_id' => config('services.zoho.client_id'),
            'client_secret' => config('services.zoho.client_secret'),
            'redirect' => config('services.zoho.redirect'),
        ];
    }

    protected function scopes(): array
    {
        return config('integrations.zoho.scopes');
    }

    protected function cursorType(): string
    {
        return IntegrationSyncCursor::ZOHO_RECEIVED_TIME;
    }

    protected function authorizationScheme(): string
    {
        return 'Zoho-oauthtoken';
    }

    /** Zoho wants comma-separated scopes, `access_type=offline` for a refresh token, and no PKCE. */
    protected function extraAuthorizeParams(?ConnectedAccount $reconnect): array
    {
        return [
            'scope' => implode(',', $this->scopes()),
            'access_type' => 'offline',
            'prompt' => 'consent',
            'code_challenge' => null,
            'code_challenge_method' => null,
        ];
    }

    public function handleCallback(string $code, string $state): ConnectedAccount
    {
        $data = $this->states->pull($state);
        if ($data === null || $data['provider'] !== $this->key()) {
            throw new OAuthCallbackException('invalid_state', 'The authorization request expired. Please try again.');
        }

        return $this->completeConnection($data['user_id'], $this->exchangeCode($code, null), $data['reconnect_account_id']);
    }

    protected function fetchIdentity(string $accessToken, array $tokens): array
    {
        $server = $this->accountsServer ?? rtrim(config('integrations.zoho.accounts_base'), '/');
        $mail = self::mailBase($server);
        $request = fn (string $path) => $this->send(fn () => $this->http()
            ->withToken($accessToken, $this->authorizationScheme())->get($mail.$path));

        $accounts = $request('/api/accounts');
        $account = $accounts->json('data.0');
        if ($accounts->failed() || ! is_array($account) || blank($account['accountId'] ?? null)) {
            throw new OAuthCallbackException('profile_failed', 'Could not read the Zoho Mail account. Make sure this login has a Zoho Mail mailbox.');
        }
        $accountId = (string) $account['accountId'];

        $folders = $request('/api/accounts/'.rawurlencode($accountId).'/folders');
        $inbox = collect($folders->json('data', []))->first(fn ($folder) => strcasecmp((string) ($folder['folderType'] ?? ''), 'Inbox') === 0);
        if ($folders->failed() || blank($inbox['folderId'] ?? null)) {
            throw new OAuthCallbackException('profile_failed', 'Could not find the Zoho Mail inbox.');
        }

        $email = $account['primaryEmailAddress'] ?? $account['mailboxAddress'] ?? $account['incomingUserName'] ?? null;
        if (blank($email)) {
            throw new OAuthCallbackException('profile_failed', 'Could not read the Zoho Mail address.');
        }

        return [
            'external_id' => $accountId,
            'email' => (string) $email,
            'display_name' => $account['displayName'] ?? $account['accountDisplayName'] ?? null,
            'metadata' => ['accounts_server' => $server, 'inbox_folder_id' => (string) $inbox['folderId']],
        ];
    }

    /** Nothing before the moment of connection is imported, so the cursor starts at "now". */
    protected function captureInitialCursor(ConnectedAccount $account): string
    {
        return (string) now()->getTimestampMs();
    }

    public function refreshToken(ConnectedAccount $account): array
    {
        $this->accountsServer = $this->accountsServerFor($account);

        return parent::refreshToken($account);
    }

    public function fetchChanges(ConnectedAccount $account): array
    {
        $cursor = $account->cursor($this->cursorType());
        if ($cursor === null) {
            $value = $this->captureInitialCursor($account);
            $account->storeCursor($this->cursorType(), $value, now());

            return ['message_ids' => [], 'cursor' => $value, 'cursor_reset' => true];
        }

        $since = (int) $cursor->cursor_value;
        $newest = $since;
        $ids = [];
        foreach ($this->inboxPages($account) as $messages) {
            $reachedOld = false;
            foreach ($messages as $message) {
                $received = (int) ($message['receivedTime'] ?? 0);
                if ($received <= $since) {
                    $reachedOld = true;

                    continue;
                }
                $ids[(string) $message['messageId']] = true;
                $newest = max($newest, $received);
            }
            if ($reachedOld) {
                break;
            }
        }

        return ['message_ids' => array_keys($ids), 'cursor' => (string) $newest, 'cursor_reset' => false];
    }

    public function fetchHistory(ConnectedAccount $account, EmailHistoryRange $range): iterable
    {
        $startMs = $range->start->getTimestampMs();
        foreach ($this->inboxPages($account) as $messages) {
            foreach ($messages as $message) {
                $received = (int) ($message['receivedTime'] ?? 0);
                if ($received > 0 && $received < $startMs) {
                    return; // newest first: everything after this is older than the range
                }
                if ($range->contains(self::time($received))) {
                    yield (string) $message['messageId'];
                }
            }
        }
    }

    public function fetchMessage(ConnectedAccount $account, string $messageId): NormalizedMessage
    {
        $details = $this->ensureOk($this->api($account, 'GET', $this->messageUrl($account, $messageId, '/details')), 'message_get')->json('data', []);
        $content = (string) $this->ensureOk($this->api($account, 'GET', $this->messageUrl($account, $messageId, '/content')), 'message_content')->json('data.content', '');

        $attachments = [];
        if ($this->hasAttachment($details)) {
            foreach ($this->attachmentList($account, $messageId) as $a) {
                $name = (string) ($a['attachmentName'] ?? 'attachment');
                $attachments[] = ['id' => (string) $a['attachmentId'], 'filename' => $name, 'mime_type' => self::mimeType($name), 'size' => (int) ($a['attachmentSize'] ?? 0)];
            }
        }

        return self::normalize([...$details, 'messageId' => $details['messageId'] ?? $messageId, 'content' => $content], $attachments);
    }

    /** @param  list<array{id: string, filename: string, mime_type: string, size: int}>  $attachments */
    public static function normalize(array $message, array $attachments = []): NormalizedMessage
    {
        [$email, $name] = AddressParser::parse(isset($message['fromAddress']) ? html_entity_decode((string) $message['fromAddress']) : null);
        $sender = isset($message['sender']) ? html_entity_decode((string) $message['sender']) : null;
        $html = (string) ($message['content'] ?? '');

        return new NormalizedMessage(
            provider: 'zoho',
            externalId: (string) $message['messageId'],
            threadId: isset($message['threadId']) ? (string) $message['threadId'] : null,
            internetMessageId: null,
            subject: isset($message['subject']) ? html_entity_decode((string) $message['subject']) : null,
            senderEmail: $email,
            senderName: $name ?? ($sender !== $email ? $sender : null),
            receivedAt: self::time((int) ($message['receivedTime'] ?? 0)),
            textBody: HtmlText::toText($html),
            htmlBody: $html !== '' ? $html : null,
            attachments: $attachments,
        );
    }

    public function fetchAttachments(ConnectedAccount $account, string $messageId): array
    {
        $out = [];
        foreach ($this->attachmentList($account, $messageId) as $a) {
            $name = (string) ($a['attachmentName'] ?? 'attachment');
            $mime = self::mimeType($name);
            if (blank($a['attachmentId'] ?? null) || ! $this->isAttachmentWanted($mime, (int) ($a['attachmentSize'] ?? 0))) {
                continue;
            }
            $content = $this->ensureOk($this->api($account, 'GET', $this->messageUrl($account, $messageId, '/attachments/'.rawurlencode((string) $a['attachmentId'])), [
                'headers' => ['Accept' => '*/*'],
            ]), 'attachment_get')->body();
            if ($content === '' || strlen($content) > (int) config('integrations.attachments.max_bytes')) {
                continue;
            }
            $out[] = ['filename' => $name, 'mime_type' => $mime, 'size' => strlen($content), 'content' => $content];
        }

        return $out;
    }

    /** Zoho Mail has no third-party push channel; the scheduled poll finds new mail. */
    public function renewSubscription(ConnectedAccount $account): array
    {
        return ['expires_at' => null];
    }

    public function revoke(ConnectedAccount $account): void
    {
        $account->loadMissing('credential');
        $token = $account->credential?->refresh_token;
        if (blank($token)) {
            return;
        }
        $url = $this->accountsServerFor($account).'/oauth/v2/token/revoke?'.http_build_query(['token' => $token]);
        $this->quietly(fn () => $this->send(fn () => $this->http()->post($url)), 'token_revoke', $account);
    }

    /**
     * Inbox pages, newest first, until a short page or the safety cap.
     *
     * @return Generator<int, list<array<string, mixed>>>
     */
    private function inboxPages(ConnectedAccount $account): Generator
    {
        $limit = (int) config('integrations.zoho.page_size', 200);
        $url = $this->mailUrl($account, '/api/accounts/'.rawurlencode($account->external_account_id).'/messages/view');
        for ($page = 0, $start = 1; $page < (int) config('integrations.zoho.max_pages', 500); $page++, $start += $limit) {
            $messages = $this->ensureOk($this->api($account, 'GET', $url, ['query' => [
                'folderId' => $this->inboxFolderId($account),
                'start' => $start,
                'limit' => $limit,
                'sortBy' => 'date',
                'sortorder' => 'false',
            ]]), 'messages_list')->json('data', []);
            $messages = array_values(array_filter(is_array($messages) ? $messages : [], fn ($m) => filled($m['messageId'] ?? null)));
            if ($messages === []) {
                return;
            }
            yield $messages;
            if (count($messages) < $limit) {
                return;
            }
        }
    }

    private function attachmentList(ConnectedAccount $account, string $messageId): array
    {
        $list = $this->ensureOk($this->api($account, 'GET', $this->messageUrl($account, $messageId, '/attachmentinfo')), 'attachment_list')->json('data.attachments', []);

        return is_array($list) ? $list : [];
    }

    private function hasAttachment(array $details): bool
    {
        return in_array((string) ($details['hasAttachment'] ?? '0'), ['1', 'true'], true);
    }

    private function messageUrl(ConnectedAccount $account, string $messageId, string $suffix): string
    {
        return $this->mailUrl($account, sprintf(
            '/api/accounts/%s/folders/%s/messages/%s%s',
            rawurlencode($account->external_account_id),
            rawurlencode($this->inboxFolderId($account)),
            rawurlencode($messageId),
            $suffix,
        ));
    }

    private function mailUrl(ConnectedAccount $account, string $path): string
    {
        return self::mailBase($this->accountsServerFor($account)).$path;
    }

    private function inboxFolderId(ConnectedAccount $account): string
    {
        $folder = $account->provider_metadata['inbox_folder_id'] ?? null;
        if (blank($folder)) {
            $this->markReauthRequired($account, 'missing_inbox_folder');
        }

        return (string) $folder;
    }

    /** The stored data centre, re-checked against the allow-list. */
    private function accountsServerFor(ConnectedAccount $account): string
    {
        $stored = $account->provider_metadata['accounts_server'] ?? null;
        $host = strtolower((string) parse_url((string) $stored, PHP_URL_HOST));
        if (! in_array($host, config('integrations.zoho.accounts_hosts', []), true)) {
            throw new ProviderException('unknown_data_center');
        }

        return 'https://'.$host;
    }

    /** https://accounts.zoho.in → https://mail.zoho.in */
    private static function mailBase(string $accountsServer): string
    {
        return 'https://'.preg_replace('/^accounts\./', 'mail.', strtolower((string) parse_url($accountsServer, PHP_URL_HOST)));
    }

    private static function time(int $milliseconds): ?CarbonImmutable
    {
        return $milliseconds > 0 ? CarbonImmutable::createFromTimestampMs($milliseconds, 'UTC') : null;
    }

    private static function mimeType(string $filename): string
    {
        return match (strtolower(pathinfo($filename, PATHINFO_EXTENSION))) {
            'pdf' => 'application/pdf',
            'jpg', 'jpeg' => 'image/jpeg',
            'png' => 'image/png',
            'webp' => 'image/webp',
            'heic' => 'image/heic',
            'gif' => 'image/gif',
            default => 'application/octet-stream',
        };
    }
}
