<?php

namespace App\Services\Bookings;

use App\Enums\BookingStatus;
use App\Enums\SourceType;
use App\Events\Bookings\BookingCancelled;
use App\Events\Bookings\BookingCreated;
use App\Events\Bookings\BookingUpdated;
use App\Models\Booking;
use App\Models\BookingSource;
use App\Models\BookingStatusHistory;
use App\Models\ExtractedData;
use App\Models\SourceRecord;
use App\Models\User;
use App\Support\ApiException;
use App\Support\AuditLogger;
use App\Support\Normalizer;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;

/**
 * The ONLY writer of `bookings` rows (docs/CONTRACTS.md §5).
 *
 * Every status or field change writes booking_status_history; every piece of
 * evidence is attached as a booking_source. Domain events fire after commit.
 */
final class BookingUpsertService
{
    /** Fields copied from validated extraction data onto the booking. */
    public const FIELDS = [
        'title', 'subcategory', 'provider', 'booking_reference', 'booking_date', 'start_datetime', 'end_datetime',
        'timezone', 'location', 'destination', 'venue', 'address', 'price', 'currency', 'payment_status',
        'ticket_url', 'provider_url',
    ];

    /** Fields a modification notice may change. */
    private const MUTABLE_FIELDS = [
        'start_datetime', 'end_datetime', 'location', 'destination', 'venue', 'address', 'price', 'currency',
        'payment_status', 'ticket_url', 'provider_url', 'timezone',
    ];

    private const METADATA_FIELDS = ['passengers', 'seat', 'travel_class', 'billing_cycle', 'passenger_details', 'details'];

    /** Metadata a later email may refresh (e.g. a chart-prepared mail adds berths). */
    private const REFRESHABLE_METADATA = ['seat', 'passenger_details'];

    public function __construct(
        private readonly BookingMatcher $matcher,
        private readonly TravelUpdates $travelUpdates,
    ) {}

    /**
     * @param  array  $data  validated booking data (BookingDataValidator output)
     * @param  bool  $highConfidence  confidence ≥ booking.ai.high_confidence
     * @param  int|null  $targetBookingId  attach to this (owned) booking instead of matching
     */
    public function upsertFromExtraction(
        SourceRecord $source,
        ?ExtractedData $extracted,
        array $data,
        string $classification,
        float $confidence,
        bool $highConfidence,
        ?int $targetBookingId = null,
    ): UpsertResult {
        $data['provider_key'] = Normalizer::key($data['provider'] ?? null);
        $data['reference_key'] = Normalizer::key($data['booking_reference'] ?? null);
        $intent = $this->intent($classification, $data['source_status'] ?? null);

        return Cache::lock('bookings:upsert:user:'.$source->user_id, 30)->block(15, function () use ($source, $extracted, $data, $intent, $confidence, $highConfidence, $targetBookingId) {
            return DB::transaction(function () use ($source, $extracted, $data, $intent, $confidence, $highConfidence, $targetBookingId) {
                if ($targetBookingId !== null) {
                    $booking = Booking::query()->where('user_id', $source->user_id)->lockForUpdate()->findOrFail($targetBookingId);
                    $this->attachSource($booking, $source, $extracted, 'document');

                    return new UpsertResult(UpsertResult::DUPLICATE, $booking);
                }

                [$booking] = $this->matcher->find($source->user_id, $data);

                if ($booking === null) {
                    if (in_array($intent, ['cancel', 'refund', 'modify'], true)) {
                        // We never tracked this booking (e.g. booked before connecting): do not import it.
                        return new UpsertResult(UpsertResult::UNMATCHED);
                    }

                    return $this->create($source, $extracted, $data, $confidence, $highConfidence);
                }

                $booking = Booking::withTrashed()->lockForUpdate()->findOrFail($booking->id);
                if ($booking->trashed()) {
                    // The user dismissed this booking; keep evidence but never resurrect it.
                    $this->attachSource($booking, $source, $extracted, 'duplicate');

                    return new UpsertResult(UpsertResult::DISMISSED, $booking);
                }

                if ($source->is_history_import && $source->source_timestamp !== null
                    && BookingSource::query()->where('booking_id', $booking->id)->where('received_at', '>', $source->source_timestamp)->exists()) {
                    $this->attachSource($booking, $source, $extracted, 'duplicate');

                    return new UpsertResult(UpsertResult::DUPLICATE, $booking);
                }

                return match ($intent) {
                    'cancel' => $this->cancel($booking, $source, $extracted, $data, $highConfidence),
                    'refund' => $this->refund($booking, $source, $extracted, $data, $highConfidence),
                    'modify' => $this->modify($booking, $source, $extracted, $data, $highConfidence),
                    default => $this->merge($booking, $source, $extracted, $data, $highConfidence),
                };
            });
        });
    }

    /** User verifies a pending detection (POST /bookings/{id}/confirm). */
    public function confirmByUser(Booking $booking, User $user): Booking
    {
        if (in_array($booking->booking_status->value, ['cancelled', 'refunded', 'failed'], true)) {
            throw new ApiException('CONFLICT', 'This booking can no longer be confirmed.', 409);
        }
        if (! $booking->needs_verification && $booking->booking_status !== BookingStatus::PendingVerification) {
            return $booking;
        }

        DB::transaction(function () use ($booking) {
            $from = $booking->booking_status->value;
            $to = $from === BookingStatus::PendingVerification->value ? BookingStatus::Confirmed->value : $from;
            $changes = ['needs_verification' => ['old' => true, 'new' => false]];
            if ($from !== $to) {
                $changes['booking_status'] = ['old' => $from, 'new' => $to];
            }
            $booking->forceFill([
                'booking_status' => $to,
                'needs_verification' => false,
                'verified_at' => now(),
                'status_changed_at' => $from !== $to ? now() : $booking->status_changed_at,
            ])->save();
            $this->history($booking, $from, $to, 'Verified by user', $changes, 'user');
            DB::afterCommit(fn () => event(new BookingUpdated($booking, $changes)));
        });

        return $booking;
    }

    /** User rejects a false detection (POST /bookings/{id}/dismiss): soft delete, history + audit kept. */
    public function dismissByUser(Booking $booking, User $user): void
    {
        DB::transaction(function () use ($booking, $user) {
            $status = $booking->booking_status->value;
            $this->history($booking, $status, $status, 'Dismissed by user as a false detection', null, 'user');
            $booking->delete();
            AuditLogger::log('booking.dismissed', $user, $booking, ['booking_status' => $status]);
        });
    }

    /** Scheduler transition confirmed → active → completed (system). No domain event: not a user-facing change. */
    public function transitionStatus(Booking $booking, BookingStatus $to, string $reason): void
    {
        DB::transaction(function () use ($booking, $to, $reason) {
            $booking = Booking::query()->lockForUpdate()->find($booking->id);
            if ($booking === null || $booking->needs_verification || BookingLifecycle::fromConfig()->targetStatus($booking) !== $to) {
                return;
            }
            $from = $booking->booking_status->value;
            $booking->forceFill(['booking_status' => $to->value, 'status_changed_at' => now()])->save();
            $this->history($booking, $from, $to->value, $reason, ['booking_status' => ['old' => $from, 'new' => $to->value]]);
        });
    }

    private function intent(string $classification, ?string $sourceStatus): string
    {
        return match (true) {
            $classification === 'booking_cancellation' || $sourceStatus === 'cancelled' => 'cancel',
            $classification === 'refund_notification' || in_array($sourceStatus, ['refunded', 'partially_refunded'], true) => 'refund',
            $classification === 'booking_modification' || $sourceStatus === 'modified' => 'modify',
            default => 'confirm',
        };
    }

    private function create(SourceRecord $source, ?ExtractedData $extracted, array $data, float $confidence, bool $high): UpsertResult
    {
        $status = $high ? BookingStatus::Confirmed : BookingStatus::PendingVerification;
        $attributes = ['user_id' => $source->user_id, 'category' => $data['category']];
        foreach (self::FIELDS as $field) {
            $attributes[$field] = $data[$field] ?? null;
        }
        $user = User::query()->with('profile')->find($source->user_id);

        $booking = new Booking;
        $booking->forceFill(array_merge($attributes, [
            'provider_key' => $data['provider_key'],
            'reference_key' => $data['reference_key'],
            'timezone' => $data['timezone'] ?? $user?->timezone() ?? config('booking.default_timezone'),
            'payment_status' => $data['payment_status'] ?? 'unknown',
            'booking_status' => $status->value,
            'confidence_score' => round($confidence, 3),
            'needs_verification' => ! $high,
            'metadata' => $this->metadata([], $data) ?: null,
            'status_changed_at' => now(),
        ]))->save();

        $this->history($booking, null, $status->value, $high ? 'Detected from '.$this->sourceLabel($source) : 'Detected from '.$this->sourceLabel($source).' (needs verification)', null, 'system', $source->id);
        $this->attachSource($booking, $source, $extracted, $this->relation($source, 'created'));
        DB::afterCommit(fn () => event(new BookingCreated($booking, [], ! $high)));

        return new UpsertResult(UpsertResult::CREATED, $booking);
    }

    /** Additional evidence for an existing booking: fill gaps only, never overwrite. */
    private function merge(Booking $booking, SourceRecord $source, ?ExtractedData $extracted, array $data, bool $high): UpsertResult
    {
        $changes = [];
        foreach (self::FIELDS as $field) {
            $new = $data[$field] ?? null;
            if ($new !== null && $this->current($booking, $field) === null) {
                $changes[$field] = ['old' => null, 'new' => $new];
            }
        }
        $from = $booking->booking_status->value;
        $to = $from;
        if ($high && $from === BookingStatus::PendingVerification->value) {
            $to = BookingStatus::Confirmed->value;
            $changes['booking_status'] = ['old' => $from, 'new' => $to];
        }
        if (! $high && $from !== BookingStatus::PendingVerification->value) {
            // Medium-confidence evidence never alters a verified booking.
            $changes = [];
        }

        $this->attachSource($booking, $source, $extracted, $this->relation($source, 'duplicate'));
        if ($changes === []) {
            return new UpsertResult(UpsertResult::DUPLICATE, $booking);
        }

        $this->apply($booking, $changes, $data);
        if ($to !== $from) {
            $booking->forceFill(['needs_verification' => false, 'status_changed_at' => now()]);
        }
        $booking->save();
        $this->history($booking, $from, $to, $to !== $from ? 'Confirmed by an additional source' : 'Details added from '.$this->sourceLabel($source), $changes, 'system', $source->id);
        DB::afterCommit(fn () => event(new BookingUpdated($booking, $changes)));

        return new UpsertResult(UpsertResult::UPDATED, $booking, $changes);
    }

    private function modify(Booking $booking, SourceRecord $source, ?ExtractedData $extracted, array $data, bool $high): UpsertResult
    {
        $changes = [];
        foreach (self::MUTABLE_FIELDS as $field) {
            $new = $data[$field] ?? null;
            if ($new !== null && $this->normalise($field, $new) !== $this->current($booking, $field)) {
                $changes[$field] = ['old' => $this->current($booking, $field), 'new' => $this->normalise($field, $new)];
            }
        }
        // Gate, terminal, platform or delay updates live in the key facts, not in columns.
        if ($details = $this->travelUpdates->detailChanges((array) ($booking->metadata['details'] ?? []), (array) ($data['details'] ?? []))) {
            $changes['details'] = $details;
        }
        $from = $booking->booking_status->value;
        $reason = $data['change_summary'] ?? 'Booking modified';

        if ($changes === []) {
            $this->attachSource($booking, $source, $extracted, $this->relation($source, 'duplicate'));

            return new UpsertResult(UpsertResult::DUPLICATE, $booking);
        }

        $this->attachSource($booking, $source, $extracted, $this->relation($source, 'updated'));

        $isVerified = $from !== BookingStatus::PendingVerification->value && $from !== BookingStatus::Detected->value;
        if (! $high && $isVerified) {
            $this->history($booking, $from, $from, 'Pending verification: unconfirmed modification received — '.$reason, $changes, 'system', $source->id);

            return new UpsertResult(UpsertResult::PENDING_CHANGE, $booking, $changes);
        }

        $to = $isVerified ? BookingStatus::Modified->value : $from;
        if ($to !== $from) {
            $changes['booking_status'] = ['old' => $from, 'new' => $to];
        }
        $this->apply($booking, $changes, $data);
        $booking->forceFill(['booking_status' => $to, 'status_changed_at' => now()])->save();
        $this->history($booking, $from, $to, $reason, $changes, 'system', $source->id);
        DB::afterCommit(fn () => event(new BookingUpdated($booking, $changes)));

        return new UpsertResult(UpsertResult::UPDATED, $booking, $changes);
    }

    private function cancel(Booking $booking, SourceRecord $source, ?ExtractedData $extracted, array $data, bool $high): UpsertResult
    {
        $from = $booking->booking_status->value;
        $this->attachSource($booking, $source, $extracted, $this->relation($source, 'cancelled'));
        if ($from === BookingStatus::Cancelled->value) {
            return new UpsertResult(UpsertResult::DUPLICATE, $booking);
        }

        $changes = ['booking_status' => ['old' => $from, 'new' => 'cancelled']];
        if (($data['payment_status'] ?? null) && $data['payment_status'] !== $booking->payment_status->value) {
            $changes['payment_status'] = ['old' => $booking->payment_status->value, 'new' => $data['payment_status']];
        }
        $reason = $data['change_summary'] ?? 'Cancellation received from '.$this->sourceLabel($source);

        if (! $high && $from !== BookingStatus::PendingVerification->value) {
            $this->history($booking, $from, $from, 'Pending verification: unconfirmed cancellation received — '.$reason, $changes, 'system', $source->id);

            return new UpsertResult(UpsertResult::PENDING_CHANGE, $booking, $changes);
        }

        $booking->forceFill(['booking_status' => 'cancelled', 'status_changed_at' => now()]);
        if (isset($changes['payment_status'])) {
            $booking->payment_status = $changes['payment_status']['new'];
        }
        $booking->save();
        $this->history($booking, $from, 'cancelled', $reason, $changes, 'system', $source->id);
        DB::afterCommit(fn () => event(new BookingCancelled($booking, $changes)));

        return new UpsertResult(UpsertResult::CANCELLED, $booking, $changes);
    }

    private function refund(Booking $booking, SourceRecord $source, ?ExtractedData $extracted, array $data, bool $high): UpsertResult
    {
        $from = $booking->booking_status->value;
        $partial = ($data['source_status'] ?? null) === 'partially_refunded' || ($data['payment_status'] ?? null) === 'partially_refunded';
        $payment = $partial ? 'partially_refunded' : 'refunded';
        // A refund for a cancelled booking only updates payment; otherwise the booking becomes refunded.
        $to = $from === 'cancelled' ? 'cancelled' : $payment;

        $changes = [];
        if ($to !== $from) {
            $changes['booking_status'] = ['old' => $from, 'new' => $to];
        }
        if ($booking->payment_status->value !== $payment) {
            $changes['payment_status'] = ['old' => $booking->payment_status->value, 'new' => $payment];
        }
        $this->attachSource($booking, $source, $extracted, $this->relation($source, 'updated'));
        if ($changes === []) {
            return new UpsertResult(UpsertResult::DUPLICATE, $booking);
        }
        $reason = $data['change_summary'] ?? 'Refund notification received';
        if (! $high && $from !== BookingStatus::PendingVerification->value) {
            $this->history($booking, $from, $from, 'Pending verification: unconfirmed refund received — '.$reason, $changes, 'system', $source->id);

            return new UpsertResult(UpsertResult::PENDING_CHANGE, $booking, $changes);
        }

        $booking->forceFill(['booking_status' => $to, 'payment_status' => $payment, 'status_changed_at' => $to !== $from ? now() : $booking->status_changed_at])->save();
        $this->history($booking, $from, $to, $reason, $changes, 'system', $source->id);
        DB::afterCommit(fn () => event(new BookingUpdated($booking, $changes)));

        return new UpsertResult(UpsertResult::UPDATED, $booking, $changes);
    }

    /** Apply a {field: {old, new}} diff (excluding status) plus metadata. */
    private function apply(Booking $booking, array $changes, array $data): void
    {
        foreach ($changes as $field => $diff) {
            if (in_array($field, self::FIELDS, true)) {
                $booking->{$field} = $diff['new'];
            }
        }
        if (isset($changes['provider'])) {
            $booking->provider_key = Normalizer::key($changes['provider']['new']);
        }
        if (isset($changes['booking_reference'])) {
            $booking->reference_key = Normalizer::key($changes['booking_reference']['new']);
        }
        $metadata = $this->metadata((array) ($booking->metadata ?? []), $data);
        $booking->metadata = $metadata ?: null;
    }

    private function metadata(array $existing, array $data): array
    {
        // Key facts merge by label, so a short follow-up email updates values without dropping the rest.
        if (! empty($data['details'])) {
            $merged = [];
            foreach ([...(array) ($existing['details'] ?? []), ...$data['details']] as $item) {
                $merged[mb_strtolower((string) ($item['label'] ?? ''))] = $item;
            }
            $existing['details'] = array_values(array_slice($merged, 0, 40));
            unset($data['details']);
        }
        foreach (self::METADATA_FIELDS as $field) {
            $value = $data[$field] ?? null;
            if ($value !== null && $value !== [] && (! isset($existing[$field]) || in_array($field, self::REFRESHABLE_METADATA, true))) {
                $existing[$field] = $value;
            }
        }

        return $existing;
    }

    /** Comparable string form of a booking attribute. */
    private function current(Booking $booking, string $field): ?string
    {
        $value = $booking->{$field};

        return match (true) {
            $value === null => null,
            $value instanceof \BackedEnum => $value->value,
            $field === 'booking_date' => $value->toDateString(),
            $value instanceof \DateTimeInterface => CarbonImmutable::instance($value)->utc()->toIso8601String(),
            default => (string) $value,
        };
    }

    private function normalise(string $field, mixed $value): string
    {
        return in_array($field, ['start_datetime', 'end_datetime'], true)
            ? CarbonImmutable::parse($value)->utc()->toIso8601String()
            : (string) $value;
    }

    private function attachSource(Booking $booking, SourceRecord $source, ?ExtractedData $extracted, string $relation): void
    {
        BookingSource::query()->firstOrCreate(
            ['booking_id' => $booking->id, 'source_record_id' => $source->id],
            ['relation' => $relation, 'extracted_data_id' => $extracted?->id, 'received_at' => $source->source_timestamp ?? now()],
        );
        $extracted?->forceFill(['booking_id' => $booking->id])->save();
    }

    private function relation(SourceRecord $source, string $relation): string
    {
        return $source->source_type === SourceType::Document ? 'document' : $relation;
    }

    private function sourceLabel(SourceRecord $source): string
    {
        return match ($source->source_type) {
            SourceType::Gmail => 'Gmail',
            SourceType::Outlook => 'Outlook',
            SourceType::Zoho => 'Zoho Mail',
            SourceType::Document => 'an uploaded document',
            default => 'a manual entry',
        };
    }

    private function history(Booking $booking, ?string $from, string $to, string $reason, ?array $changes, string $by = 'system', ?int $sourceRecordId = null): void
    {
        BookingStatusHistory::query()->create([
            'booking_id' => $booking->id,
            'from_status' => $from,
            'to_status' => $to,
            'changed_by' => $by,
            'reason' => mb_substr($reason, 0, 500),
            'changes' => $changes ?: null,
            'source_record_id' => $sourceRecordId,
            'created_at' => now(),
        ]);
    }
}
