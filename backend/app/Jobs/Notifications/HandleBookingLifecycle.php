<?php

namespace App\Jobs\Notifications;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Models\Booking;
use App\Models\User;
use App\Services\Events\EventBookingMatcher;
use App\Services\Notifications\NotificationService;
use App\Services\Reminders\ReminderGenerator;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;

/** Notification + reminders + event matching for one booking lifecycle event. */
class HandleBookingLifecycle implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable;

    public const CREATED = 'created';

    public const UPDATED = 'updated';

    public const CANCELLED = 'cancelled';

    /** Fields whose change is worth telling the user about. */
    private const MEANINGFUL = [
        'start_datetime' => 'time', 'end_datetime' => 'time', 'location' => 'location', 'destination' => 'location',
        'venue' => 'location', 'address' => 'location', 'booking_status' => 'status',
    ];

    public int $tries = 3;

    public array $backoff = [10, 60, 300];

    public function __construct(
        public readonly int $bookingId,
        public readonly string $kind,
        public readonly array $changes = [],
        public readonly bool $needsVerification = false,
        // Changes the person made themselves: refresh reminders and event links, but send no notification.
        public readonly bool $silent = false,
    ) {}

    public function handle(NotificationService $notifications, ReminderGenerator $reminders, EventBookingMatcher $matcher): void
    {
        $booking = Booking::withTrashed()->find($this->bookingId);
        $user = $booking ? User::query()->find($booking->user_id) : null;
        if (! $booking || ! $user) {
            return;
        }

        $route = ['route' => "/bookings/{$booking->id}", 'booking_id' => $booking->id];

        match ($this->silent ? null : $this->kind) {
            self::CREATED => $this->created($notifications, $user, $booking, $route),
            self::UPDATED => $this->updated($notifications, $user, $booking, $route),
            self::CANCELLED => $notifications->send($user, 'booking_cancelled', 'Booking cancelled', $booking->title, $route, "booking_cancelled:{$booking->id}"),
            default => null,
        };

        if ($this->kind === self::CANCELLED) {
            $reminders->cancelForBooking($booking);
        } elseif (! $booking->trashed()) {
            $reminders->generateForBooking($booking);
        }
        $matcher->matchBooking($booking);
    }

    private function created(NotificationService $notifications, User $user, Booking $booking, array $route): void
    {
        if ($this->needsVerification || $booking->needs_verification) {
            $notifications->send($user, 'booking_detected', 'Please verify a new booking',
                "We found “{$booking->title}”. Tap to confirm or dismiss it.",
                $route + ['needs_verification' => true], "booking_detected:{$booking->id}");

            return;
        }
        $title = $booking->category === BookingCategory::Subscription ? 'New subscription detected' : 'New booking detected';
        $notifications->send($user, 'booking_detected', $title, $booking->title, $route, "booking_detected:{$booking->id}");
    }

    private function updated(NotificationService $notifications, User $user, Booking $booking, array $route): void
    {
        $changed = array_intersect_key($this->changes, self::MEANINGFUL);
        // The user confirming a pending detection is not news to them.
        $status = fn (string $k) => ($v = $changed['booking_status'][$k] ?? null) instanceof \BackedEnum ? $v->value : $v;
        if (isset($changed['booking_status']) && in_array($status('old'), [BookingStatus::PendingVerification->value, BookingStatus::Detected->value], true)
            && $status('new') === BookingStatus::Confirmed->value) {
            unset($changed['booking_status']);
        }
        if ($changed === []) {
            return;
        }

        $labels = array_values(array_unique(array_map(fn ($f) => self::MEANINGFUL[$f], array_keys($changed))));
        $body = "{$booking->title}: ".implode(', ', $labels).' changed.';
        $key = "booking_modified:{$booking->id}:".substr(sha1(json_encode(array_map(fn ($c) => is_array($c) ? ($c['new'] ?? null) : $c, $changed))), 0, 16);

        $notifications->send($user, 'booking_modified', 'Booking updated', $body, $route, $key);
    }
}
