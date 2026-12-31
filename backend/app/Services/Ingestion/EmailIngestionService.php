<?php

namespace App\Services\Ingestion;

use App\Data\EmailHistoryRange;
use App\Data\NormalizedMessage;
use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Email\Exceptions\ProviderException;
use App\Jobs\Processing\ProcessSourceRecord;
use App\Models\ConnectedAccount;
use App\Models\RawIngestionRecord;
use App\Models\SourceMessage;
use App\Models\SourceRecord;
use App\Models\SyncLog;
use Illuminate\Database\Eloquent\Builder;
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
        private readonly EmailQrImageCollector $qrImages,
    ) {}

    /** @return string outcome: duplicate | gone | ignored | queued */
    public function ingest(ConnectedAccount $account, string $messageId, ?int $syncLogId = null, ?EmailHistoryRange $history = null): string
    {
        $existing = $this->sourceMessage($account, $messageId)->first();
        if ($existing !== null && ! $this->canImportAgain($existing, $history)) {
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

        if ($history !== null && ! $history->contains($message->receivedAt)) {
            return 'ignored';
        }

        $reason = $this->eligibility->ignoreReason($account, $message, $history !== null);
        $attachments = $reason === null && $message->attachments !== [] ? $provider->fetchAttachments($account, $messageId) : [];
        if ($reason === null) {
            // Many event tickets show the QR inside the mail instead of attaching it.
            $attachments = [...$attachments, ...$this->qrImages->collect($message->htmlBody)];
        }

        try {
            $outcome = DB::transaction(function () use ($account, $message, $reason, $attachments, $syncLogId, $history) {
                $sourceMessage = $this->sourceMessage($account, $message->externalId)->lockForUpdate()->first();
                if ($sourceMessage !== null && ! $this->canImportAgain($sourceMessage, $history)) {
                    return 'duplicate';
                }

                $sourceMessage ??= new SourceMessage;
                $sourceMessage->fill([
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
                ])->save();

                if ($reason !== null) {
                    return 'ignored';
                }

                $record = $sourceMessage->sourceRecord()->first() ?? new SourceRecord;
                $record->fill([
                    'user_id' => $account->user_id,
                    'source_type' => $account->provider,
                    'source_message_id' => $sourceMessage->id,
                    'content_hash' => $this->contentHash($message),
                    'source_timestamp' => $message->receivedAt,
                    'status' => 'pending',
                    'is_history_import' => $history !== null,
                    'sync_log_id' => $syncLogId,
                ])->save();

                RawIngestionRecord::query()->updateOrCreate(['source_record_id' => $record->id], [
                    'content_type' => 'text/plain',
                    'body' => $this->bodyText($message),
                    'attachments_meta' => array_map(fn (array $a) => [
                        'filename' => $a['filename'],
                        'mime_type' => $a['mime_type'],
                        'size' => $a['size'],
                        'content_base64' => base64_encode($a['content']),
                    ], $attachments) ?: null,
                    'purged_at' => null,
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

    private function sourceMessage(ConnectedAccount $account, string $messageId): Builder
    {
        return SourceMessage::query()->where('connected_account_id', $account->id)->where('external_message_id', $messageId);
    }

    private function canImportAgain(SourceMessage $message, ?EmailHistoryRange $history): bool
    {
        if ($history === null) {
            return false;
        }
        if (in_array($message->ignore_reason, [MessageEligibility::BEFORE_CONNECTION, MessageEligibility::FORWARDED_BEFORE_CONNECTION], true)) {
            return true;
        }

        $record = $message->sourceRecord;

        // A booking previously discarded by the extraction stage's connection-date check.
        return $record !== null && ! $record->is_history_import && $record->status === 'ignored'
            && $record->extractions()->where('status', 'ignored')->where('is_booking', true)->exists();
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
