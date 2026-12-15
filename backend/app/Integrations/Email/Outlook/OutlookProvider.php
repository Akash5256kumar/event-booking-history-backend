<?php

namespace App\Integrations\Email\Outlook;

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
use Illuminate\Support\Str;
use Throwable;

/** Microsoft Graph mail adapter (spec §11). Delegated Mail.Read; delta-query incremental sync. */
class OutlookProvider extends AbstractOAuthEmailProvider
{
    private const INBOX_RESOURCE = "me/mailFolders('inbox')/messages";

    private const MESSAGE_SELECT = 'id,conversationId,internetMessageId,subject,from,sender,receivedDateTime,body,hasAttachments,categories';

    public function key(): string
    {
        return 'outlook';
    }

    protected function authorizeEndpoint(): string
    {
        return $this->loginUrl('authorize');
    }

    protected function tokenEndpoint(): string
    {
        return $this->loginUrl('token');
    }

    protected function credentials(): array
    {
        return [
            'client_id' => config('services.microsoft.client_id'),
            'client_secret' => config('services.microsoft.client_secret'),
            'redirect' => config('services.microsoft.redirect'),
        ];
    }

    protected function scopes(): array
    {
        return config('integrations.outlook.scopes');
    }

    protected function cursorType(): string
    {
        return IntegrationSyncCursor::GRAPH_DELTA_LINK;
    }

    protected function extraAuthorizeParams(?ConnectedAccount $reconnect): array
    {
        return array_filter([
            'response_mode' => 'query',
            'prompt' => $reconnect ? null : 'select_account',
            'login_hint' => $reconnect?->email,
        ]);
    }

    protected function fetchIdentity(string $accessToken, array $tokens): array
    {
        $response = $this->send(fn () => $this->http()->withToken($accessToken)
            ->get($this->graph('/me'), ['$select' => 'id,mail,userPrincipalName,displayName']));
        if ($response->failed() || blank($response->json('id'))) {
            throw new OAuthCallbackException('profile_failed', 'Could not read the Microsoft profile.');
        }

        return [
            'external_id' => (string) $response->json('id'),
            'email' => (string) ($response->json('mail') ?: $response->json('userPrincipalName')),
            'display_name' => $response->json('displayName'),
        ];
    }

    /** Pages through the inbox delta WITHOUT processing anything until a deltaLink is issued. */
    protected function captureInitialCursor(ConnectedAccount $account): string
    {
        $url = $this->graph("/me/mailFolders('inbox')/messages/delta");
        $query = ['$select' => 'id'];
        $max = (int) config('integrations.outlook.max_delta_pages', 2000);

        for ($page = 0; $page < $max; $page++) {
            $response = $this->ensureOk($this->api($account, 'GET', $url, [
                'query' => $query,
                'headers' => ['Prefer' => 'odata.maxpagesize=200'],
            ]), 'delta_initial');
            if ($delta = ($response->json()['@odata.deltaLink'] ?? null)) {
                return (string) $delta;
            }
            $url = $this->deltaUrl((string) ($response->json()['@odata.nextLink'] ?? null));
            $query = [];
            if ($url === '') {
                break;
            }
        }

        throw new ProviderException('delta_initial_incomplete');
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
        $url = $this->deltaUrl($cursor->cursor_value);
        for ($page = 0; $page < (int) config('integrations.outlook.max_delta_pages', 2000); $page++) {
            $response = $this->api($account, 'GET', $url, ['headers' => ['Prefer' => 'odata.maxpagesize=100']]);

            $code = $this->providerErrorCode($response);
            if ($response->status() === 410 || in_array($code, ['syncStateNotFound', 'resyncRequired', 'syncStateInvalid'], true)) {
                // Delta token expired: re-establish without back-filling (spec §11).
                $value = $this->captureInitialCursor($account);
                $account->storeCursor($this->cursorType(), $value);

                return ['message_ids' => [], 'cursor' => $value, 'cursor_reset' => true];
            }
            $this->ensureOk($response, 'delta');

            foreach ($response->json('value', []) as $item) {
                if (isset($item['id']) && ! array_key_exists('@removed', $item)) {
                    $ids[$item['id']] = true;
                }
            }

            if ($delta = ($response->json()['@odata.deltaLink'] ?? null)) {
                return ['message_ids' => array_keys($ids), 'cursor' => (string) $delta, 'cursor_reset' => false];
            }
            $url = $this->deltaUrl((string) ($response->json()['@odata.nextLink'] ?? null));
            if ($url === '') {
                break;
            }
        }

        throw new ProviderException('delta_incomplete');
    }

    private function deltaUrl(string $url): string
    {
        if ($url === '') {
            return $url;
        }
        $base = rtrim(config('integrations.outlook.graph_base'), '/').'/';
        if (! str_starts_with($url, $base)) {
            throw new ProviderException('untrusted_delta_url');
        }

        return $url;
    }

    public function fetchHistory(ConnectedAccount $account, EmailHistoryRange $range): iterable
    {
        $url = $this->graph('/'.self::INBOX_RESOURCE);
        $query = [
            '$select' => 'id',
            '$top' => 200,
            '$filter' => sprintf('receivedDateTime ge %s and receivedDateTime lt %s', $range->start->toIso8601ZuluString(), $range->endExclusive->toIso8601ZuluString()),
        ];
        while ($url !== '') {
            $response = $this->ensureOk($this->api($account, 'GET', $url, ['query' => $query]), 'messages_list');
            foreach ($response->json('value', []) as $message) {
                if (isset($message['id'])) {
                    yield (string) $message['id'];
                }
            }
            $url = $this->deltaUrl((string) ($response->json()['@odata.nextLink'] ?? null));
            $query = [];
        }
    }

    public function fetchMessage(ConnectedAccount $account, string $messageId): NormalizedMessage
    {
        $message = $this->ensureOk($this->api($account, 'GET', $this->graph('/me/messages/'.rawurlencode($messageId)), [
            'query' => ['$select' => self::MESSAGE_SELECT],
            'headers' => ['Prefer' => 'outlook.body-content-type="text"'],
        ]), 'message_get')->json();

        $attachments = [];
        if (! empty($message['hasAttachments'])) {
            foreach ($this->attachmentList($account, $messageId) as $a) {
                $attachments[] = ['id' => (string) $a['id'], 'filename' => (string) ($a['name'] ?? 'attachment'), 'mime_type' => strtolower((string) ($a['contentType'] ?? 'application/octet-stream')), 'size' => (int) ($a['size'] ?? 0)];
            }
        }

        return self::normalize($message, $attachments);
    }

    /** @param  list<array{id: string, filename: string, mime_type: string, size: int}>  $attachments */
    public static function normalize(array $message, array $attachments = []): NormalizedMessage
    {
        $from = $message['from']['emailAddress'] ?? $message['sender']['emailAddress'] ?? [];
        [$email] = AddressParser::parse($from['address'] ?? null);
        $content = (string) ($message['body']['content'] ?? '');
        $isHtml = strtolower((string) ($message['body']['contentType'] ?? 'text')) === 'html';

        try {
            $received = isset($message['receivedDateTime']) ? CarbonImmutable::parse($message['receivedDateTime'])->utc() : null;
        } catch (Throwable) {
            $received = null;
        }

        return new NormalizedMessage(
            provider: 'outlook',
            externalId: (string) $message['id'],
            threadId: $message['conversationId'] ?? null,
            internetMessageId: isset($message['internetMessageId']) ? trim($message['internetMessageId'], '<> ') : null,
            subject: $message['subject'] ?? null,
            senderEmail: $email,
            senderName: $from['name'] ?? null,
            receivedAt: $received,
            textBody: $isHtml ? HtmlText::toText($content) : HtmlText::tidy($content),
            htmlBody: $isHtml ? $content : null,
            attachments: $attachments,
            labels: array_values($message['categories'] ?? []),
        );
    }

    public function fetchAttachments(ConnectedAccount $account, string $messageId): array
    {
        $out = [];
        foreach ($this->attachmentList($account, $messageId) as $a) {
            $mime = strtolower((string) ($a['contentType'] ?? ''));
            $isFile = ($a['@odata.type'] ?? '#microsoft.graph.fileAttachment') === '#microsoft.graph.fileAttachment';
            if (! $isFile || ! $this->isAttachmentWanted($mime, (int) ($a['size'] ?? 0))) {
                continue;
            }
            $full = $this->ensureOk($this->api($account, 'GET', $this->graph('/me/messages/'.rawurlencode($messageId).'/attachments/'.rawurlencode($a['id']))), 'attachment_get');
            $content = base64_decode((string) $full->json('contentBytes'), true);
            if ($content === false || strlen($content) > (int) config('integrations.attachments.max_bytes')) {
                continue;
            }
            $out[] = ['filename' => (string) ($a['name'] ?? 'attachment'), 'mime_type' => $mime, 'size' => strlen($content), 'content' => $content];
        }

        return $out;
    }

    public function renewSubscription(ConnectedAccount $account): array
    {
        $notificationUrl = config('services.microsoft.webhook_url');
        if (blank($notificationUrl)) {
            return ['expires_at' => null];
        }

        $expiresAt = now()->addMinutes((int) config('integrations.outlook.subscription_minutes', 4200))->utc();
        $existing = $account->subscriptions()->where('provider', 'outlook')->whereNotNull('provider_subscription_id')->latest('id')->first();

        if ($existing !== null && $existing->status === 'active' && $existing->expires_at?->isFuture()) {
            $response = $this->api($account, 'PATCH', $this->graph('/subscriptions/'.rawurlencode($existing->provider_subscription_id)), [
                'json' => ['expirationDateTime' => $expiresAt->format('Y-m-d\TH:i:s.v\Z')],
            ]);
            if ($response->successful()) {
                $existing->forceFill(['status' => 'active', 'expires_at' => $expiresAt, 'last_renewed_at' => now()])->save();

                return ['expires_at' => $expiresAt->toIso8601String()];
            }
            if ($response->status() !== 404) {
                $this->ensureOk($response, 'subscription_renew');
            }
        }

        // Create (or re-create after removal/expiry) with a fresh clientState secret.
        $clientState = Str::random(64);
        $response = $this->ensureOk($this->api($account, 'POST', $this->graph('/subscriptions'), ['json' => array_filter([
            'changeType' => 'created',
            'notificationUrl' => $notificationUrl,
            'lifecycleNotificationUrl' => config('integrations.outlook.lifecycle_url'),
            'resource' => self::INBOX_RESOURCE,
            'expirationDateTime' => $expiresAt->format('Y-m-d\TH:i:s.v\Z'),
            'clientState' => $clientState,
        ])]), 'subscription_create');

        $account->subscriptions()->where('provider', 'outlook')->delete();
        $account->subscriptions()->create([
            'provider' => 'outlook',
            'provider_subscription_id' => (string) $response->json('id'),
            'resource' => self::INBOX_RESOURCE,
            'client_state' => $clientState,
            'status' => 'active',
            'expires_at' => $response->json('expirationDateTime') ? CarbonImmutable::parse($response->json('expirationDateTime')) : $expiresAt,
            'last_renewed_at' => now(),
        ]);

        return ['expires_at' => $expiresAt->toIso8601String()];
    }

    /**
     * Microsoft offers no per-app refresh-token revocation endpoint; we delete the Graph
     * subscription and the caller discards the stored tokens.
     */
    public function revoke(ConnectedAccount $account): void
    {
        $account->loadMissing('credential');
        if ($account->credential === null) {
            return;
        }
        foreach ($account->subscriptions()->where('provider', 'outlook')->whereNotNull('provider_subscription_id')->get() as $sub) {
            $this->quietly(fn () => $this->api($account, 'DELETE', $this->graph('/subscriptions/'.rawurlencode($sub->provider_subscription_id))), 'subscription_delete', $account);
        }
    }

    private function attachmentList(ConnectedAccount $account, string $messageId): array
    {
        return $this->ensureOk($this->api($account, 'GET', $this->graph('/me/messages/'.rawurlencode($messageId).'/attachments'), [
            'query' => ['$select' => 'id,name,contentType,size,isInline'],
        ]), 'attachment_list')->json('value', []);
    }

    private function graph(string $path): string
    {
        return rtrim(config('integrations.outlook.graph_base'), '/').$path;
    }

    private function loginUrl(string $endpoint): string
    {
        return rtrim(config('integrations.outlook.login_base'), '/').'/'.config('services.microsoft.tenant', 'common').'/oauth2/v2.0/'.$endpoint;
    }
}
