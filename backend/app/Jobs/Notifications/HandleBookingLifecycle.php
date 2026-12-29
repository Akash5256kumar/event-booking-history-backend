<?php

namespace App\Jobs\Notifications;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Models\Booking;
use App\Models\User;
use App\Services\Events\EventBookingMatcher;
use App\Services\Notifications\NotificationService;
use App\Services\Reminders\ReminderGenerator;
use Carbon\CarbonImmutable;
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
        'venue' => 'location', 'address' => 'location', 'booking_status' => 'status', 'details' => 'details',
    ];

    private const PLACE_LABELS = ['venue' => 'venue', 'location' => 'location', 'destination' => 'destination', 'address' => 'address'];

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

        [$title, $body] = $this->changeMessage($user, $booking, $changed);
        $key = "booking_modified:{$booking->id}:".substr(sha1(json_encode(array_map(fn ($c) => is_array($c) ? ($c['new'] ?? null) : $c, $changed))), 0, 16);

        $notifications->send($user, 'booking_modified', $title, $body, $route, $key);
    }

    /**
     * Spells out what changed: "Now Tue 30 Dec, 7:25 AM (was 6:40 AM). Gate: B12."
     *
     * @return array{0: string, 1: string}
     */
    private function changeMessage(User $user, Booking $booking, array $changed): array
    {
        $timezone = $booking->timezone ?: $user->timezone();
        $parts = [];
        $title = null;

        if ($new = $changed['start_datetime']['new'] ?? null) {
            $title = 'Time changed';
            $after = CarbonImmutable::parse($new)->setTimezone($timezone);
            $before = ($old = $changed['start_datetime']['old'] ?? null) ? CarbonImmutable::parse($old)->setTimezone($timezone) : null;
            $parts[] = 'Now '.$after->format('D j M, g:i A')
                .($before ? ' (was '.$before->format($before->isSameDay($after) ? 'g:i A' : 'D j M, g:i A').')' : '');
        }
        foreach (self::PLACE_LABELS as $field => $label) {
            if (filled($value = $changed[$field]['new'] ?? null)) {
                $title ??= ucfirst($label).' changed';
                $parts[] = 'New '.$label.': '.$value;
            }
        }
        $details = (array) ($changed['details']['new'] ?? []);
        foreach ($details as $label => $value) {
            $parts[] = "{$label}: {$value}";
        }
        if ($details !== []) {
            $title ??= count($details) === 1 ? array_key_first($details).' updated' : 'Travel update';
        }

        if ($parts === []) {
            $labels = array_values(array_unique(array_map(fn ($f) => self::MEANINGFUL[$f], array_keys($changed))));

            return ['Booking updated', "{$booking->title}: ".implode(', ', $labels).' changed.'];
        }

        return ["{$title}: {$booking->title}", implode('. ', $parts).'.'];
    }
}
