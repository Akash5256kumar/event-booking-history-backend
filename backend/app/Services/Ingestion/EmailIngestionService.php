<?php

namespace App\Services\Ingestion;

use App\Data\NormalizedMessage;
use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Email\Exceptions\ProviderException;
use App\Jobs\Processing\ProcessSourceRecord;
use App\Models\ConnectedAccount;
use App\Models\RawIngestionRecord;
use App\Models\SourceMessage;
use App\Models\SourceRecord;
use App\Models\SyncLog;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

/**
 * Stores one provider message exactly once and, when eligible, hands it to the booking
 * pipeline (SourceRecord + RawIngestionRecord → ProcessSourceRecord). Content is never logged.
 */
class EmailIngestionService
{
    public function __construct(
        private readonly EmailProviderManager $providers,
        private readonly MessageEligibility $eligibility,
    ) {}

    /** @return string outcome: duplicate | gone | ignored | queued */
    public function ingest(ConnectedAccount $account, string $messageId, ?int $syncLogId = null): string
    {
        if ($this->exists($account, $messageId)) {
            return 'duplicate';
        }

        $provider = $this->providers->forAccount($account);
        try {
            $message = $provider->fetchMessage($account, $messageId);
        } catch (ProviderException $e) {
            if ($e->httpStatus === 404) {
                return 'gone'; // deleted before we got to it
            }
            throw $e;
        }

        $reason = $this->eligibility->ignoreReason($account, $message);
        $attachments = $reason === null && $message->attachments !== [] ? $provider->fetchAttachments($account, $messageId) : [];

        try {
            $outcome = DB::transaction(function () use ($account, $message, $reason, $attachments, $syncLogId) {
                $sourceMessage = SourceMessage::query()->create([
                    'user_id' => $account->user_id,
                    'connected_account_id' => $account->id,
                    'provider' => $account->provider,
                    'external_message_id' => $message->externalId,
                    'thread_id' => $message->threadId ? substr($message->threadId, 0, 191) : null,
                    'internet_message_id' => $message->internetMessageId ? substr($message->internetMessageId, 0, 191) : null,
                    'subject' => $message->subject,
                    'sender_email' => $message->senderEmail ? substr($message->senderEmail, 0, 255) : null,
                    'sender_name' => $message->senderName ? mb_substr($message->senderName, 0, 255) : null,
                    'received_at' => $message->receivedAt,
                    'status' => $reason === null ? 'processed' : 'ignored',
                    'ignore_reason' => $reason,
                    'processed_at' => now(),
                ]);

                if ($reason !== null) {
                    return 'ignored';
                }

                $record = SourceRecord::query()->create([
                    'user_id' => $account->user_id,
                    'source_type' => $account->provider,
                    'source_message_id' => $sourceMessage->id,
                    'content_hash' => $this->contentHash($message),
                    'source_timestamp' => $message->receivedAt,
                    'status' => 'pending',
                ]);

                RawIngestionRecord::query()->create([
                    'source_record_id' => $record->id,
                    'content_type' => 'text/plain',
                    'body' => $this->bodyText($message),
                    'attachments_meta' => array_map(fn (array $a) => [
                        'filename' => $a['filename'],
                        'mime_type' => $a['mime_type'],
                        'size' => $a['size'],
                        'content_base64' => base64_encode($a['content']),
                    ], $attachments) ?: null,
                    'expires_at' => now()->addDays((int) config('booking.privacy.raw_content_retention_days', 30)),
                ]);

                ProcessSourceRecord::dispatch($record->id, $syncLogId)->afterCommit();

                return 'queued';
            });
        } catch (UniqueConstraintViolationException) {
            return 'duplicate'; // a concurrent worker stored it first
        }

        if ($syncLogId !== null && $outcome === 'queued') {
            SyncLog::query()->whereKey($syncLogId)->increment('messages_processed');
        }
        Log::info('email.message_ingested', ['account_id' => $account->id, 'outcome' => $outcome, 'reason' => $reason]);

        return $outcome;
    }

    private function exists(ConnectedAccount $account, string $messageId): bool
    {
        return SourceMessage::query()->where('connected_account_id', $account->id)->where('external_message_id', $messageId)->exists();
    }

    /** Body handed to the extractor: header lines + plain text (untrusted content). */
    private function bodyText(NormalizedMessage $message): string
    {
        $from = trim(($message->senderName ? $message->senderName.' ' : '').($message->senderEmail ? '<'.$message->senderEmail.'>' : ''));

        return implode("\n", [
            'Subject: '.($message->subject ?? ''),
            'From: '.$from,
            'Date: '.($message->receivedAt?->toIso8601String() ?? ''),
            '',
            $message->textBody,
        ]);
    }

    private function contentHash(NormalizedMessage $message): string
    {
        $normalised = mb_strtolower(preg_replace('/\s+/u', ' ', ($message->subject ?? '').' '.$message->textBody) ?? '');

        return hash('sha256', trim($normalised));
    }
}
