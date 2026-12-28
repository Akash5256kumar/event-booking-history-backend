<?php

namespace App\Contracts;

use App\Data\EmailHistoryRange;
use App\Data\NormalizedMessage;
use App\Models\ConnectedAccount;
use App\Models\User;

/**
 * Spec §12: one ingestion interface for Gmail and Outlook. Implementations:
 * GmailProvider, OutlookProvider (+ sandbox fakes when credentials are absent).
 * Booking logic never lives here; providers only move and normalise mail.
 */
interface EmailProviderInterface
{
    /** Provider key: 'gmail' | 'outlook' | 'zoho'. */
    public function key(): string;

    /** Start OAuth. @return array{authorization_url: string, state: string, expires_at: string} */
    public function authorize(User $user, ?ConnectedAccount $reconnect = null): array;

    /** Finish OAuth: store encrypted tokens, create/refresh the account and capture the initial cursor. */
    public function handleCallback(string $code, string $state): ConnectedAccount;

    /** Refresh the access token. @return array{access_token: string, expires_at: string|null} */
    public function refreshToken(ConnectedAccount $account): array;

    /**
     * Changes since the stored cursor. The caller advances the cursor after enqueueing messages.
     *
     * @return array{message_ids: list<string>, cursor: string|null, cursor_reset: bool}
     */
    public function fetchChanges(ConnectedAccount $account): array;

    /** @return iterable<string> Inbox message IDs received within the requested range. */
    public function fetchHistory(ConnectedAccount $account, EmailHistoryRange $range): iterable;

    public function commitCursor(ConnectedAccount $account, string $cursor): void;

    public function fetchMessage(ConnectedAccount $account, string $messageId): NormalizedMessage;

    /** @return list<array{filename: string, mime_type: string, size: int, content: string}> */
    public function fetchAttachments(ConnectedAccount $account, string $messageId): array;

    /** Create or renew Gmail watch / Graph subscription. @return array{expires_at: string|null} */
    public function renewSubscription(ConnectedAccount $account): array;

    /** Revoke tokens and remove provider-side subscriptions (best effort). */
    public function revoke(ConnectedAccount $account): void;
}
