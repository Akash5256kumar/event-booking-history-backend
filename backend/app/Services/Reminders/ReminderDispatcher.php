<?php

namespace App\Services\Reminders;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Enums\EventStatus;
use App\Enums\ReminderStatus;
use App\Models\Booking;
use App\Models\Event;
use App\Models\User;
use App\Models\UserReminder;
use App\Services\Notifications\NotificationService;
use Carbon\CarbonInterface;
use Illuminate\Support\Facades\DB;

/**
 * Sends due reminders exactly once. Each reminder is claimed under a row lock and flipped from
 * `scheduled` atomically, and the notification is deduped by `reminder:{id}`, so overlapping
 * workers or repeated runs never double-send.
 */
class ReminderDispatcher
{
    public function __construct(private readonly NotificationService $notifications) {}

    /** @return int reminders sent */
    public function dispatchDue(int $limit = 500): int
    {
        $ids = UserReminder::query()
            ->where('status', ReminderStatus::Scheduled->value)
            ->where('remind_at', '<=', now())
            ->orderBy('remind_at')->limit($limit)->pluck('id');

        $sent = 0;
        foreach ($ids as $id) {
            $sent += $this->dispatchOne($id) ? 1 : 0;
        }

        return $sent;
    }

    private function dispatchOne(int $id): bool
    {
        return DB::transaction(function () use ($id) {
            $reminder = UserReminder::query()->whereKey($id)
                ->where('status', ReminderStatus::Scheduled->value)
                ->lockForUpdate()->first();
            if ($reminder === null) {
                return false; // claimed by another worker
            }

            $user = User::query()->find($reminder->user_id);
            [$type, $title, $body, $data, $start] = $this->content($reminder) ?? [null, null, null, null, null];

            if ($user === null || $type === null || $start->lessThanOrEqualTo(now())) {
                // Target gone, cancelled, or already started: a late reminder would be misleading.
                $reminder->update(['status' => ReminderStatus::Cancelled]);

                return false;
            }

            $notification = $this->notifications->send($user, $type, $title, $body, $data, "reminder:{$reminder->id}");
            $reminder->update([
                'status' => $notification ? ReminderStatus::Sent : ReminderStatus::Cancelled,
                'sent_at' => $notification ? now() : null,
                'notification_id' => $notification?->id,
            ]);

            return $notification !== null;
        });
    }

    /** @return array{0: string, 1: string, 2: string, 3: array, 4: CarbonInterface}|null */
    private function content(UserReminder $reminder): ?array
    {
        if ($reminder->remindable_type === 'booking') {
            $booking = Booking::query()->where('user_id', $reminder->user_id)->find($reminder->remindable_id);
            if (! $booking || ! $booking->start_datetime || in_array($booking->booking_status, [BookingStatus::Cancelled, BookingStatus::Refunded, BookingStatus::Failed, BookingStatus::Completed], true)) {
                return null;
            }

            $renewal = $booking->category === BookingCategory::Subscription;

            return ['booking_reminder', $renewal ? "Renewing soon: {$booking->title}" : "Upcoming: {$booking->title}",
                ($renewal ? 'Renews ' : 'Starts ').$this->relative($booking->start_datetime).'.',
                ['route' => "/bookings/{$booking->id}", 'booking_id' => $booking->id, 'reminder_id' => $reminder->id], $booking->start_datetime];
        }

        $event = Event::query()->find($reminder->remindable_id);
        if (! $event || in_array($event->event_status, [EventStatus::Cancelled, EventStatus::Postponed, EventStatus::Completed], true)) {
            return null;
        }

        return ['event_reminder', "Event reminder: {$event->title}", 'Starts '.$this->relative($event->start_datetime).'.',
            ['route' => "/events/{$event->id}", 'event_id' => $event->id, 'reminder_id' => $reminder->id], $event->start_datetime];
    }

    private function relative(CarbonInterface $start): string
    {
        return $start->diffForHumans(now(), ['syntax' => CarbonInterface::DIFF_RELATIVE_TO_NOW, 'parts' => 2]);
    }
}
