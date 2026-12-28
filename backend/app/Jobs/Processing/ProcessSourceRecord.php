<?php

namespace App\Jobs\Processing;

use App\Contracts\BookingExtractionInterface;
use App\Enums\DocumentStatus;
use App\Enums\SourceType;
use App\Models\Booking;
use App\Models\SourceRecord;
use App\Models\SyncLog;
use App\Services\Accounts\HistoryImportTracker;
use App\Services\Bookings\BookingUpsertService;
use App\Services\Bookings\EmailAttachmentArchiver;
use App\Services\Bookings\UpsertResult;
use App\Services\Extraction\AttachmentTextExtractor;
use App\Services\Extraction\ExtractionSchema;
use Carbon\CarbonImmutable;
use Carbon\Exceptions\InvalidFormatException;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldBeUniqueUntilProcessing;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\Middleware\WithoutOverlapping;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class ProcessSourceRecord implements ShouldBeUniqueUntilProcessing, ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable;

    public int $tries = 4;

    public int $timeout = 110;

    public int $uniqueFor = 900;

    public function __construct(public readonly int $sourceRecordId, public readonly ?int $syncLogId = null) {}

    public function uniqueId(): string
    {
        return (string) $this->sourceRecordId;
    }

    public function backoff(): array
    {
        return [30, 120, 600];
    }

    public function middleware(): array
    {
        return [(new WithoutOverlapping('source-extraction:'.$this->sourceRecordId))->releaseAfter(30)->expireAfter(150)];
    }

    public function handle(BookingExtractionInterface $extractor, BookingUpsertService $bookings, AttachmentTextExtractor $textExtractor, EmailAttachmentArchiver $archiver, HistoryImportTracker $tracker): void
    {
        try {
            $this->process($extractor, $bookings, $textExtractor, $archiver);
        } finally {
            $tracker->completeIfDone($this->syncLogId);
        }
    }

    private function process(BookingExtractionInterface $extractor, BookingUpsertService $bookings, AttachmentTextExtractor $textExtractor, EmailAttachmentArchiver $archiver): void
    {
        $source = SourceRecord::query()->with(['raw', 'document', 'sourceMessage.connectedAccount', 'user.profile'])->find($this->sourceRecordId);
        if ($source === null || ! in_array($source->status, ['pending', 'processing', 'failed'], true)) {
            return;
        }

        $source->update(['status' => 'processing']);
        $source->document?->update(['processing_status' => DocumentStatus::Processing]);
        $raw = $source->raw;
        $document = $source->document;
        if ($document === null && ($raw === null || $raw->purged_at !== null || $raw->expires_at->isPast())) {
            $source->update(['status' => 'ignored']);

            return;
        }
        $text = $raw?->body ?? '';
        $attachments = $raw?->attachments_meta ?? [];

        if ($document !== null) {
            $content = Storage::disk($document->disk)->get($document->path);
            if (! is_string($content)) {
                throw new \RuntimeException('Document could not be read.');
            }
            $attachments[] = ['filename' => $document->original_name, 'mime_type' => $document->mime_type, 'content_base64' => base64_encode($content)];
        }

        foreach ($attachments as $attachment) {
            if (AttachmentTextExtractor::isPdf($attachment['mime_type'])) {
                $pdfText = $textExtractor->pdfText(base64_decode($attachment['content_base64'], true) ?: '');
                if ($pdfText !== null) {
                    $text .= "\n\n".$pdfText;
                }
            }
        }

        $timezone = $source->user->timezone();
        $result = $extractor->extract([
            'subject' => $source->sourceMessage?->subject,
            'sender' => $source->sourceMessage?->sender_email,
            'received_at' => $source->source_timestamp?->toIso8601String(),
            'source_type' => $source->source_type->value,
            'timezone' => $timezone,
            'text' => mb_substr($text, 0, (int) config('booking.ai.max_input_chars')),
            'attachments' => $attachments,
        ]);
        $classification = $result['classification'];
        $confidence = max(0, min(1, (float) $result['confidence']));
        $valid = $extractor->validate([...($result['booking'] ?? []), '_fallback_timezone' => $timezone]);
        $isBooking = $result['is_booking'] && in_array($classification, ExtractionSchema::BOOKING_CLASSIFICATIONS, true);
        $historical = $isBooking && $this->historical($source, $valid['data'], $result);
        $status = match (true) {
            ! $isBooking, $historical => 'ignored',
            ! $valid['valid'] => 'invalid',
            $confidence < config('booking.ai.medium_confidence') => 'low_confidence',
            $confidence < config('booking.ai.high_confidence') => 'needs_review',
            default => 'valid',
        };

        $savedBookingId = null;
        DB::transaction(function () use ($source, $document, $result, $classification, $isBooking, $confidence, $valid, $status, $bookings, &$savedBookingId): void {
            $extraction = $source->extractions()->create([
                'ai_provider' => config('booking.ai.provider'), 'model' => $result['model'] ?? null,
                'prompt_version' => ExtractionSchema::PROMPT_VERSION, 'classification' => $classification,
                'is_booking' => $isBooking, 'confidence' => $confidence, 'payload' => $isBooking && $status !== 'ignored' ? $valid['data'] : null,
                'missing_fields' => $result['missing_fields'] ?? [], 'validation_errors' => $isBooking ? $valid['errors'] : [],
                'status' => $status, 'input_tokens' => $result['input_tokens'] ?? null, 'output_tokens' => $result['output_tokens'] ?? null,
            ]);
            $bookingId = $document?->booking_id;
            if (in_array($status, ['valid', 'needs_review'], true)) {
                $outcome = $bookings->upsertFromExtraction($source, $extraction, $valid['data'], $classification, $confidence, $status === 'valid', $bookingId);
                $bookingId = $outcome->booking?->id;
                $extraction->update(['booking_id' => $bookingId]);
                $counter = match ($outcome->action) {
                    UpsertResult::CREATED => 'bookings_created',
                    UpsertResult::UPDATED, UpsertResult::CANCELLED => 'bookings_updated',
                    default => null,
                };
                if ($counter !== null && $this->syncLogId !== null) {
                    SyncLog::query()->whereKey($this->syncLogId)->increment($counter);
                }
            }

            $source->update(['status' => $status === 'ignored' ? 'ignored' : 'processed']);
            $document?->update(['booking_id' => $bookingId, 'processing_status' => $bookingId ? DocumentStatus::Processed : DocumentStatus::NeedsReview]);
            $savedBookingId = $bookingId;
        });

        // Keep the email's tickets/QR codes with the booking (uploaded documents are already stored).
        if ($savedBookingId !== null && $document === null && ($raw?->attachments_meta ?? []) !== []) {
            $booking = Booking::query()->find($savedBookingId);
            if ($booking !== null) {
                $archiver->archive($booking, $raw->attachments_meta);
            }
        }
    }

    public function failed(): void
    {
        $source = SourceRecord::query()->with('document')->find($this->sourceRecordId);
        if ($source?->status === 'processing') {
            $source->update(['status' => 'failed']);
            $source->document?->update(['processing_status' => DocumentStatus::Failed, 'processing_error' => 'Extraction could not be completed.']);
        }
        app(HistoryImportTracker::class)->completeIfDone($this->syncLogId);
    }

    private function historical(SourceRecord $source, array $booking, array $result): bool
    {
        if (! in_array($source->source_type, [SourceType::Gmail, SourceType::Outlook, SourceType::Zoho], true)) {
            return false;
        }
        $account = $source->sourceMessage?->connectedAccount;
        $threshold = $account?->cursor_established_at;
        if ($threshold === null) {
            return true;
        }
        if ($source->is_history_import) {
            return false;
        }
        $threshold = $threshold->toImmutable()->subMinutes((int) config('booking.historical_tolerance_minutes'));
        if (filled($result['original_sent_at'] ?? null)) {
            try {
                if (CarbonImmutable::parse($result['original_sent_at'])->lt($threshold)) {
                    return true;
                }
            } catch (InvalidFormatException) {
                return true;
            }
        }

        return isset($booking['booking_date']) && $booking['booking_date'] < $threshold->setTimezone($booking['timezone'])->toDateString()
            && ! in_array($result['classification'], ['booking_cancellation', 'refund_notification', 'booking_modification'], true);
    }
}
