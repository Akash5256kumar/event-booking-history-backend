<?php

namespace App\Services\Reminders;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Enums\EventStatus;
use App\Enums\ReminderStatus;
use App\Models\AppSetting;
use App\Models\Booking;
use App\Models\Event;
use App\Models\UserPreference;
use App\Models\UserReminder;
use Carbon\CarbonInterface;

/**
 * Default reminders for bookings (spec §19). Offsets: category override > user default >
 * app setting > config. Unique (user, remindable, offset) prevents duplicates; regeneration
 * moves remind_at when a start time changes and cancels reminders of cancelled bookings.
 */
class ReminderGenerator
{
    private const REMINDABLE_STATUSES = [BookingStatus::Confirmed, BookingStatus::PendingVerification, BookingStatus::Active, BookingStatus::Modified];

    /** @return int number of scheduled reminders for the booking after generation */
    public function generateForBooking(Booking $booking): int
    {
        if ($booking->trashed() || in_array($booking->booking_status, [BookingStatus::Cancelled, BookingStatus::Refunded, BookingStatus::Failed], true)) {
            $this->cancelForBooking($booking);

            return 0;
        }
        if (! in_array($booking->booking_status, self::REMINDABLE_STATUSES, true) || ! $booking->start_datetime) {
            return 0;
        }

        $now = now();
        foreach ($this->offsetsFor($booking) as $offset) {
            $remindAt = $booking->start_datetime->copy()->subMinutes($offset);
            if ($remindAt->lessThanOrEqualTo($now)) {
                continue;
            }
            UserReminder::query()->firstOrCreate(
                ['user_id' => $booking->user_id, 'remindable_type' => 'booking', 'remindable_id' => $booking->id, 'offset_minutes' => $offset],
                ['remind_at' => $remindAt, 'status' => ReminderStatus::Scheduled, 'source' => 'default'],
            );
        }

        $this->reschedule('booking', $booking->id, $booking->start_datetime);

        return UserReminder::query()->where('remindable_type', 'booking')->where('remindable_id', $booking->id)
            ->where('status', ReminderStatus::Scheduled->value)->count();
    }

    public function cancelForBooking(Booking $booking): int
    {
        return UserReminder::query()->where('remindable_type', 'booking')->where('remindable_id', $booking->id)
            ->where('status', ReminderStatus::Scheduled->value)
            ->update(['status' => ReminderStatus::Cancelled->value, 'updated_at' => now()]);
    }

    /** Keeps event reminders in step with event date changes and cancellations. */
    public function syncEventReminders(Event $event): void
    {
        if (in_array($event->event_status, [EventStatus::Cancelled, EventStatus::Postponed], true)) {
            UserReminder::query()->where('remindable_type', 'event')->where('remindable_id', $event->id)
                ->where('status', ReminderStatus::Scheduled->value)
                ->update(['status' => ReminderStatus::Cancelled->value, 'updated_at' => now()]);

            return;
        }
        $this->reschedule('event', $event->id, $event->start_datetime);
    }

    /** Minutes before a subscription renews. */
    public const SUBSCRIPTION_OFFSETS = [4320, 1440];

    /** @return list<int> minutes before start */
    public function offsetsFor(Booking $booking): array
    {
        $pref = UserPreference::query()->where('user_id', $booking->user_id)->first();
        $category = $booking->category?->value;
        $offsets = ($category ? ($pref?->category_reminder_offsets[$category] ?? null) : null)
            // Renewals need notice days ahead, not hours: 3 days and 1 day before by default.
            ?? ($category === BookingCategory::Subscription->value ? self::SUBSCRIPTION_OFFSETS : null)
            ?? $pref?->default_reminder_offsets
            ?? AppSetting::get('reminders.default_offsets')
            ?? config('booking.reminders.default_offsets', [1440, 720, 180, 60]);

        return array_values(array_unique(array_filter(array_map('intval', (array) $offsets), fn ($m) => $m > 0 && $m <= 43200)));
    }

    /** Recompute remind_at for every non-cancelled reminder of a remindable after a start change. */
    private function reschedule(string $type, int $id, ?CarbonInterface $start): void
    {
        if ($start === null) {
            return;
        }
        $now = now();
        UserReminder::query()->where('remindable_type', $type)->where('remindable_id', $id)
            ->whereIn('status', [ReminderStatus::Scheduled->value, ReminderStatus::Sent->value])
            ->get()
            ->each(function (UserReminder $r) use ($start, $now) {
                $remindAt = $start->copy()->subMinutes($r->offset_minutes);
                if ($r->remind_at->equalTo($remindAt)) {
                    return;
                }
                $r->remind_at = $remindAt;
                if ($remindAt->greaterThan($now)) {
                    // Start moved: a reminder already sent for the old time fires again.
                    $r->status = ReminderStatus::Scheduled;
                    $r->sent_at = null;
                } elseif ($r->status === ReminderStatus::Scheduled) {
                    $r->status = ReminderStatus::Cancelled;
                }
                $r->save();
            });
    }
}
