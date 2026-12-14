<?php

namespace App\Services\Reminders;

use App\Enums\EventStatus;
use App\Enums\ReminderStatus;
use App\Models\Booking;
use App\Models\Event;
use App\Models\User;
use App\Models\UserReminder;
use App\Support\ApiException;
use Carbon\CarbonInterface;
use Illuminate\Validation\ValidationException;

/** User-managed reminders (API). A reminder on a public event is how a user saves it. */
class ReminderService
{
    public function create(User $user, string $type, int $remindableId, int $offset): UserReminder
    {
        $start = $this->resolveStart($user, $type, $remindableId);
        $remindAt = $this->remindAt($start, $offset);

        $reminder = UserReminder::query()->firstOrNew([
            'user_id' => $user->id, 'remindable_type' => $type, 'remindable_id' => $remindableId, 'offset_minutes' => $offset,
        ]);
        $reminder->fill(['remind_at' => $remindAt, 'status' => ReminderStatus::Scheduled, 'source' => 'custom', 'sent_at' => null]);
        $reminder->save();

        return $reminder;
    }

    public function updateOffset(UserReminder $reminder, int $offset): UserReminder
    {
        $duplicate = UserReminder::query()->where('user_id', $reminder->user_id)
            ->where('remindable_type', $reminder->remindable_type)->where('remindable_id', $reminder->remindable_id)
            ->where('offset_minutes', $offset)->whereKeyNot($reminder->id)->exists();
        if ($duplicate) {
            throw new ApiException('CONFLICT', 'A reminder with this offset already exists.', 409);
        }

        $user = User::query()->findOrFail($reminder->user_id);
        $start = $this->resolveStart($user, $reminder->remindable_type, $reminder->remindable_id);
        $reminder->fill([
            'offset_minutes' => $offset, 'remind_at' => $this->remindAt($start, $offset),
            'status' => ReminderStatus::Scheduled, 'source' => 'custom', 'sent_at' => null,
        ])->save();

        return $reminder;
    }

    /** Deleting keeps the row as `cancelled` so default regeneration does not resurrect it. */
    public function delete(UserReminder $reminder): void
    {
        $reminder->update(['status' => ReminderStatus::Cancelled]);
    }

    private function resolveStart(User $user, string $type, int $id): CarbonInterface
    {
        if ($type === 'booking') {
            // Not owned → 404 (never leak existence).
            $booking = Booking::query()->ownedBy($user)->findOrFail($id);
            if (! $booking->start_datetime) {
                throw ValidationException::withMessages(['remindable_id' => 'This booking has no start time.']);
            }

            return $booking->start_datetime;
        }

        $event = Event::query()->findOrFail($id);
        if ($event->start_datetime->isPast() || in_array($event->event_status, [EventStatus::Cancelled, EventStatus::Completed], true)) {
            throw ValidationException::withMessages(['remindable_id' => 'Reminders can only be set for upcoming events.']);
        }

        return $event->start_datetime;
    }

    private function remindAt(CarbonInterface $start, int $offset): CarbonInterface
    {
        $remindAt = $start->copy()->subMinutes($offset);
        if ($remindAt->isPast()) {
            throw ValidationException::withMessages(['offset_minutes' => 'The reminder time has already passed.']);
        }

        return $remindAt;
    }
}
