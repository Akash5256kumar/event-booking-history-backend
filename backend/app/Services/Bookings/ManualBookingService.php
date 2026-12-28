<?php

namespace App\Services\Bookings;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Enums\BookingSubcategory;
use App\Enums\PaymentStatus;
use App\Events\Bookings\BookingCreated;
use App\Events\Bookings\BookingUpdated;
use App\Models\Booking;
use App\Models\BookingSource;
use App\Models\BookingStatusHistory;
use App\Models\SourceRecord;
use App\Models\User;
use App\Services\Reminders\ReminderGenerator;
use App\Support\AuditLogger;
use App\Support\Normalizer;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

/**
 * Bookings and events the person adds or edits by hand. Every field is optional. What the
 * person enters is treated as verified, and no notification is sent for their own changes.
 */
class ManualBookingService
{
    /** Columns a person may set; `notes` is kept in metadata. */
    private const FIELDS = [
        'title', 'category', 'subcategory', 'provider', 'booking_reference', 'start_datetime', 'end_datetime',
        'timezone', 'location', 'destination', 'venue', 'address', 'price', 'currency', 'payment_status',
        'ticket_url', 'provider_url',
    ];

    public function __construct(private readonly ReminderGenerator $reminders) {}

    /** @return array<string, mixed> */
    public static function rules(): array
    {
        return [
            'title' => 'nullable|string|max:255',
            'category' => ['nullable', Rule::enum(BookingCategory::class)],
            'subcategory' => ['nullable', Rule::enum(BookingSubcategory::class)],
            'provider' => 'nullable|string|max:160',
            'booking_reference' => 'nullable|string|max:120',
            'start_datetime' => 'nullable|date',
            'end_datetime' => ['nullable', 'date', ...(request()->filled('start_datetime') ? ['after_or_equal:start_datetime'] : [])],
            'timezone' => 'nullable|timezone:all',
            'location' => 'nullable|string|max:255',
            'destination' => 'nullable|string|max:255',
            'venue' => 'nullable|string|max:255',
            'address' => 'nullable|string|max:500',
            'price' => 'nullable|numeric|min:0|max:9999999999',
            'currency' => 'nullable|string|size:3|alpha',
            'payment_status' => ['nullable', Rule::enum(PaymentStatus::class)],
            'ticket_url' => 'nullable|url|max:1000',
            'provider_url' => 'nullable|url|max:1000',
            'notes' => 'nullable|string|max:2000',
        ];
    }

    /** @param  array<string, mixed>  $data  validated input */
    public function create(User $user, array $data): Booking
    {
        return DB::transaction(function () use ($user, $data): Booking {
            $values = $this->values($data);
            $category = $values['category'] ?? BookingCategory::Other->value;

            $booking = new Booking;
            $booking->forceFill([
                ...array_fill_keys(self::FIELDS, null),
                ...$values,
                'user_id' => $user->id,
                'category' => $category,
                'title' => filled($values['title'] ?? null) ? $values['title'] : self::defaultTitle($category, $values['provider'] ?? null),
                'provider_key' => Normalizer::key($values['provider'] ?? null),
                'reference_key' => Normalizer::key($values['booking_reference'] ?? null),
                'timezone' => $values['timezone'] ?? $user->timezone(),
                'payment_status' => $values['payment_status'] ?? PaymentStatus::Unknown->value,
                'booking_status' => BookingStatus::Confirmed->value,
                'needs_verification' => false,
                'verified_at' => now(),
                'metadata' => filled($data['notes'] ?? null) ? ['notes' => $data['notes']] : null,
                'status_changed_at' => now(),
            ])->save();

            $source = SourceRecord::query()->create([
                'user_id' => $user->id, 'source_type' => 'manual', 'source_timestamp' => now(), 'status' => 'processed',
            ]);
            BookingSource::query()->create([
                'booking_id' => $booking->id, 'source_record_id' => $source->id, 'relation' => 'created', 'received_at' => now(),
            ]);
            $this->history($booking, null, BookingStatus::Confirmed->value, 'Added manually', null, $source->id);
            AuditLogger::log('booking.created_manually', $user, $booking);
            DB::afterCommit(fn () => event(new BookingCreated($booking, [], false, byUser: true)));

            return $booking;
        });
    }

    /**
     * Change only the fields that were sent; a field sent empty is cleared. Editing a detected
     * booking also confirms it, because the person has now checked it.
     *
     * @param  array<string, mixed>  $data  validated input
     */
    public function update(Booking $booking, User $user, array $data): Booking
    {
        return DB::transaction(function () use ($booking, $user, $data): Booking {
            $values = $this->values($data);
            if (array_key_exists('title', $values) && blank($values['title'])) {
                $values['title'] = self::defaultTitle($values['category'] ?? $booking->category->value, $values['provider'] ?? $booking->provider);
            }
            if (array_key_exists('category', $values) && $values['category'] === null) {
                $values['category'] = BookingCategory::Other->value;
            }
            if (array_key_exists('payment_status', $values) && $values['payment_status'] === null) {
                $values['payment_status'] = PaymentStatus::Unknown->value;
            }
            if (array_key_exists('timezone', $values) && $values['timezone'] === null) {
                $values['timezone'] = $user->timezone();
            }

            $changes = [];
            foreach ($values as $field => $new) {
                $old = self::comparable($booking, $field);
                if ($old !== self::comparableValue($field, $new)) {
                    $changes[$field] = ['old' => $old, 'new' => $new];
                }
            }
            if (array_key_exists('notes', $data)) {
                $metadata = (array) ($booking->metadata ?? []);
                $oldNotes = $metadata['notes'] ?? null;
                if (filled($data['notes'])) {
                    $metadata['notes'] = $data['notes'];
                } else {
                    unset($metadata['notes']);
                }
                if (($metadata['notes'] ?? null) !== $oldNotes) {
                    $changes['notes'] = ['old' => $oldNotes, 'new' => $metadata['notes'] ?? null];
                }
                $booking->metadata = $metadata ?: null;
            }

            $from = $booking->booking_status->value;
            $to = in_array($from, [BookingStatus::PendingVerification->value, BookingStatus::Detected->value], true) ? BookingStatus::Confirmed->value : $from;
            if ($booking->needs_verification) {
                $changes['needs_verification'] = ['old' => true, 'new' => false];
            }
            if ($to !== $from) {
                $changes['booking_status'] = ['old' => $from, 'new' => $to];
            }
            if ($changes === []) {
                return $booking;
            }

            $booking->forceFill($values);
            if (array_key_exists('provider', $values)) {
                $booking->provider_key = Normalizer::key($values['provider']);
            }
            if (array_key_exists('booking_reference', $values)) {
                $booking->reference_key = Normalizer::key($values['booking_reference']);
            }
            $booking->forceFill([
                'booking_status' => $to,
                'needs_verification' => false,
                'verified_at' => $booking->verified_at ?? now(),
                'status_changed_at' => $to !== $from ? now() : $booking->status_changed_at,
            ])->save();

            $this->history($booking, $from, $to, 'Edited by user', $changes);
            AuditLogger::log('booking.edited', $user, $booking, ['fields' => array_keys($changes)]);
            DB::afterCommit(fn () => event(new BookingUpdated($booking, $changes, false, byUser: true)));

            return $booking;
        });
    }

    /**
     * Soft delete, so a later email about the same booking is recognised and does not bring it back.
     */
    public function delete(Booking $booking, User $user): void
    {
        DB::transaction(function () use ($booking, $user): void {
            $status = $booking->booking_status->value;
            $this->history($booking, $status, $status, 'Deleted by user', null);
            $this->reminders->cancelForBooking($booking);
            $booking->delete();
            AuditLogger::log('booking.deleted', $user, $booking, ['booking_status' => $status]);
        });
    }

    /**
     * Validated input reduced to booking columns, with dates in UTC and currency upper-cased.
     *
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    private function values(array $data): array
    {
        $values = [];
        foreach (self::FIELDS as $field) {
            if (! array_key_exists($field, $data)) {
                continue;
            }
            $value = is_string($data[$field]) ? trim($data[$field]) : $data[$field];
            $values[$field] = match (true) {
                $value === null, $value === '' => null,
                in_array($field, ['start_datetime', 'end_datetime'], true) => CarbonImmutable::parse($value)->utc(),
                $field === 'currency' => strtoupper($value),
                $field === 'price' => round((float) $value, 2),
                default => $value,
            };
        }

        return $values;
    }

    private static function comparable(Booking $booking, string $field): mixed
    {
        return self::comparableValue($field, $booking->{$field});
    }

    private static function comparableValue(string $field, mixed $value): mixed
    {
        return match (true) {
            $value === null => null,
            $value instanceof \BackedEnum => $value->value,
            $value instanceof \DateTimeInterface => CarbonImmutable::instance($value)->utc()->toIso8601String(),
            $field === 'price' => number_format((float) $value, 2, '.', ''),
            default => (string) $value,
        };
    }

    private static function defaultTitle(string $category, ?string $provider): string
    {
        if (filled($provider)) {
            return $provider;
        }

        return match ($category) {
            'travel' => 'Travel booking',
            'accommodation' => 'Stay',
            'entertainment' => 'Event',
            'sports' => 'Sports event',
            'professional' => 'Work event',
            'subscription' => 'Subscription',
            default => 'Booking',
        };
    }

    private function history(Booking $booking, ?string $from, string $to, string $reason, ?array $changes, ?int $sourceRecordId = null): void
    {
        $encoded = $changes === null ? null : array_map(fn (array $diff) => array_map(
            fn ($value) => $value instanceof \DateTimeInterface ? CarbonImmutable::instance($value)->utc()->toIso8601String() : $value,
            $diff,
        ), $changes);

        BookingStatusHistory::query()->create([
            'booking_id' => $booking->id,
            'from_status' => $from,
            'to_status' => $to,
            'changed_by' => 'user',
            'reason' => $reason,
            'changes' => $encoded ?: null,
            'source_record_id' => $sourceRecordId,
            'created_at' => now(),
        ]);
    }
}
