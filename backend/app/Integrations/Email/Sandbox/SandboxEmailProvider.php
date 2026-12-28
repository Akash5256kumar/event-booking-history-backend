<?php

namespace App\Integrations\Email\Sandbox;

use App\Contracts\EmailProviderInterface;
use App\Data\EmailHistoryRange;
use App\Data\NormalizedMessage;
use App\Integrations\Email\Exceptions\OAuthCallbackException;
use App\Integrations\Email\Exceptions\ProviderException;
use App\Integrations\Email\OAuth\OAuthStateStore;
use App\Integrations\Email\Support\AddressParser;
use App\Integrations\Email\Support\HtmlText;
use App\Models\ConnectedAccount;
use App\Models\User;
use App\Services\Accounts\ConnectedAccountRegistrar;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Str;

/**
 * Local/demo mailbox (never enabled in production — see config/integrations.php).
 * Reads JSON messages dropped into storage/app/sandbox-inbox/{account_id}/*.json so the full
 * ingestion pipeline can be exercised without Google/Microsoft credentials.
 */
class SandboxEmailProvider implements EmailProviderInterface
{
    private const CURSOR = 'sandbox_seen';

    public function __construct(
        private readonly string $providerKey,
        private readonly OAuthStateStore $states,
        private readonly ConnectedAccountRegistrar $registrar,
    ) {}

    public function key(): string
    {
        return $this->providerKey;
    }

    /** Connect is immediate: the account exists (with its cursor) before the URL is opened. */
    public function authorize(User $user, ?ConnectedAccount $reconnect = null): array
    {
        $account = $this->registrar->register($user->id, $this->providerKey, [
            'external_id' => 'sandbox-'.$this->providerKey.'-'.$user->id,
            'email' => 'sandbox+'.$this->providerKey.'@example.test',
            'display_name' => 'Sandbox '.ucfirst($this->providerKey),
        ], ['access_token' => 'sandbox-'.Str::random(16), 'refresh_token' => null, 'expires_in' => null, 'scope' => 'sandbox'], $reconnect?->id, sandbox: true);

        if ($account->cursors()->where('cursor_type', self::CURSOR)->doesntExist()) {
            $files = File::glob($this->inbox($account).'/*.json');
            $seen = array_map(fn (string $file) => pathinfo($file, PATHINFO_FILENAME), $files);
            $account->storeCursor(self::CURSOR, json_encode($seen, JSON_THROW_ON_ERROR), now());
        }
        File::ensureDirectoryExists($this->inbox($account));

        $state = $this->states->create($user->id, $this->providerKey, $account->id, sandbox: true);
        $route = match ($this->providerKey) {
            'gmail' => 'v1.oauth.google.callback',
            'zoho' => 'v1.oauth.zoho.callback',
            default => 'v1.oauth.microsoft.callback',
        };

        return [
            'authorization_url' => route($route, ['code' => 'sandbox', 'state' => $state['state']]),
            'state' => $state['state'],
            'expires_at' => $state['expires_at']->toIso8601String(),
        ];
    }

    public function handleCallback(string $code, string $state): ConnectedAccount
    {
        $data = $this->states->pull($state);
        if ($data === null || ! $data['sandbox'] || $data['provider'] !== $this->providerKey) {
            throw new OAuthCallbackException('invalid_state');
        }

        return ConnectedAccount::query()->where('user_id', $data['user_id'])->findOrFail($data['reconnect_account_id']);
    }

    public function refreshToken(ConnectedAccount $account): array
    {
        return ['access_token' => 'sandbox', 'expires_at' => null];
    }

    public function fetchChanges(ConnectedAccount $account): array
    {
        $cursor = $account->cursor(self::CURSOR);
        $seen = $cursor ? (json_decode($cursor->cursor_value, true) ?: []) : [];
        $new = [];
        foreach (File::glob($this->inbox($account).'/*.json') as $file) {
            $id = pathinfo($file, PATHINFO_FILENAME);
            if (! in_array($id, $seen, true)) {
                $new[] = $id;
            }
        }
        sort($new);
        $value = json_encode(array_values(array_merge($seen, $new)));

        return ['message_ids' => $new, 'cursor' => $value, 'cursor_reset' => false];
    }

    public function commitCursor(ConnectedAccount $account, string $cursor): void
    {
        $account->storeCursor(self::CURSOR, $cursor);
    }

    public function fetchHistory(ConnectedAccount $account, EmailHistoryRange $range): iterable
    {
        foreach (File::glob($this->inbox($account).'/*.json') as $file) {
            $id = pathinfo($file, PATHINFO_FILENAME);
            if ($range->contains($this->fetchMessage($account, $id)->receivedAt)) {
                yield $id;
            }
        }
    }

    public function fetchMessage(ConnectedAccount $account, string $messageId): NormalizedMessage
    {
        $data = $this->read($account, $messageId);
        [$email, $name] = AddressParser::parse(is_array($data['from'] ?? null)
            ? (($data['from']['name'] ?? '').' <'.($data['from']['email'] ?? '').'>')
            : ($data['from'] ?? null));
        $html = $data['html'] ?? null;

        return new NormalizedMessage(
            provider: $this->providerKey,
            externalId: $messageId,
            threadId: null,
            internetMessageId: $data['message_id'] ?? null,
            subject: $data['subject'] ?? null,
            senderEmail: $email,
            senderName: $name,
            receivedAt: isset($data['received_at']) ? CarbonImmutable::parse($data['received_at'])->utc() : CarbonImmutable::now(),
            textBody: isset($data['text']) ? HtmlText::tidy($data['text']) : ($html ? HtmlText::toText($html) : ''),
            htmlBody: $html,
            attachments: array_map(fn ($a, $i) => [
                'id' => (string) $i,
                'filename' => (string) ($a['filename'] ?? 'attachment'),
                'mime_type' => strtolower((string) ($a['mime_type'] ?? 'application/octet-stream')),
                'size' => strlen((string) base64_decode((string) ($a['content_base64'] ?? ''), true)),
            ], $data['attachments'] ?? [], array_keys($data['attachments'] ?? [])),
        );
    }

    public function fetchAttachments(ConnectedAccount $account, string $messageId): array
    {
        $out = [];
        foreach ($this->read($account, $messageId)['attachments'] ?? [] as $a) {
            $content = (string) base64_decode((string) ($a['content_base64'] ?? ''), true);
            $mime = strtolower((string) ($a['mime_type'] ?? ''));
            if (strlen($content) <= (int) config('integrations.attachments.max_bytes') && in_array($mime, config('integrations.attachments.mime_types'), true)) {
                $out[] = ['filename' => (string) ($a['filename'] ?? 'attachment'), 'mime_type' => $mime, 'size' => strlen($content), 'content' => $content];
            }
        }

        return $out;
    }

    public function renewSubscription(ConnectedAccount $account): array
    {
        return ['expires_at' => null];
    }

    public function revoke(ConnectedAccount $account): void {}

    private function read(ConnectedAccount $account, string $messageId): array
    {
        $path = $this->inbox($account).'/'.basename($messageId).'.json';
        if (! is_file($path)) {
            throw new ProviderException('message_get_failed', 404);
        }
        $data = json_decode((string) file_get_contents($path), true);
        if (! is_array($data)) {
            throw new ProviderException('sandbox_message_invalid', 422);
        }

        return $data;
    }

    private function inbox(ConnectedAccount $account): string
    {
        return rtrim(config('integrations.sandbox_inbox_path'), '/').'/'.$account->id;
    }
}
