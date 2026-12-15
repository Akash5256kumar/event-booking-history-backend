<?php

namespace App\Services\Events;

use App\Enums\EventStatus;
use App\Enums\ReminderStatus;
use App\Models\Event;
use App\Models\EventBooking;
use App\Models\User;
use App\Models\UserReminder;
use App\Services\Notifications\NotificationService;
use App\Services\Reminders\ReminderGenerator;

/**
 * Tells users who linked a booking to an event, or set an event reminder, that the event was
 * postponed / cancelled / rescheduled. Uses the `event_reminder` notification type (the user
 * opted in to updates for this event); `data.reason` = `event_status_changed`.
 */
class EventChangeNotifier
{
    public function __construct(
        private readonly NotificationService $notifications,
        private readonly ReminderGenerator $reminders,
    ) {}

    /** Notifications owed after one upsert (new event in interests / status change). */
    public function afterUpsert(EventUpsertResult $outcome): void
    {
        if ($outcome->event && $outcome->action === EventUpsertResult::CREATED) {
            $this->recommend($outcome->event);
        }
        if ($outcome->significantChange && $outcome->event) {
            $this->handle($outcome->event, $outcome->previousStatus);
        }
    }

    /**
     * An event is being removed: treat it as cancelled so linked users and reminder holders are
     * told, and their reminders are cancelled, before the row disappears.
     */
    public function removed(Event $event): int
    {
        $previous = $event->event_status?->value;
        if ($previous === EventStatus::Cancelled->value || $previous === EventStatus::Completed->value) {
            return 0;
        }
        $event->update(['event_status' => EventStatus::Cancelled]);

        return $this->handle($event, $previous);
    }

    public function recommend(Event $event): void
    {
        if ($event->event_category_id === null || $event->event_status !== EventStatus::Scheduled || $event->start_datetime->isPast()) {
            return;
        }
        User::query()
            ->whereHas('interests', fn ($query) => $query->where('event_categories.id', $event->event_category_id))
            ->whereHas('preference', function ($query) use ($event): void {
                $query->where('event_city', $event->city)->where('event_country', $event->country);
            })
            ->whereDoesntHave('bookings.eventLinks', fn ($links) => $links->where('event_id', $event->id))
            ->eachById(function (User $user) use ($event): void {
                $this->notifications->send($user, 'event_recommended', 'New event in your interests', $event->title,
                    ['route' => "/events/{$event->id}", 'event_id' => $event->id], "event_recommended:{$event->id}");
            });
    }

    public function handle(Event $event, ?string $previousStatus): int
    {
        // Resolve recipients before reminders are re-synced (cancellation cancels them).
        $userIds = EventBooking::query()->where('event_id', $event->id)->pluck('user_id')
            ->merge(UserReminder::query()
                ->where('remindable_type', 'event')->where('remindable_id', $event->id)
                ->whereIn('status', [ReminderStatus::Scheduled->value, ReminderStatus::Sent->value])
                ->pluck('user_id'))
            ->unique()->values();

        $this->reminders->syncEventReminders($event);

        if ($userIds->isEmpty()) {
            return 0;
        }

        [$title, $body] = $this->message($event);
        $key = sprintf('event_status:%d:%s:%d', $event->id, $event->event_status->value, $event->start_datetime->getTimestamp());
        $sent = 0;
        User::query()->whereIn('id', $userIds)->each(function (User $user) use ($event, $title, $body, $key, $previousStatus, &$sent) {
            $n = $this->notifications->send($user, 'event_reminder', $title, $body, [
                'route' => "/events/{$event->id}",
                'event_id' => $event->id,
                'reason' => 'event_status_changed',
                'event_status' => $event->event_status->value,
                'previous_status' => $previousStatus,
            ], $key);
            $sent += $n ? 1 : 0;
        });

        return $sent;
    }

    private function message(Event $event): array
    {
        return match ($event->event_status) {
            EventStatus::Cancelled => ["Event cancelled: {$event->title}", 'The organiser has cancelled this event. Check the event page for refund details.'],
            EventStatus::Postponed => ["Event postponed: {$event->title}", 'This event has been postponed. A new date has not been announced yet.'],
            EventStatus::Rescheduled => ["Event rescheduled: {$event->title}", 'This event has a new date or time. Open it to see the updated schedule.'],
            default => ["Event update: {$event->title}", 'This event is back on schedule.'],
        };
    }
}
