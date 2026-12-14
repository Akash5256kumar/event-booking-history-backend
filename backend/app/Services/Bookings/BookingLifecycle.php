<?php

namespace App\Services\Bookings;

use App\Enums\BookingStatus;
use App\Enums\BookingTimeline;
use App\Models\Booking;
use Carbon\CarbonImmutable;
use Carbon\CarbonInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;

/**
 * Booking lifecycle rules (spec §14). Pure functions of status + start/end +
 * subcategory default duration + "now" (UTC). The SQL scope below implements
 * exactly the same rules so timeline filters paginate correctly; a unit test
 * asserts both agree.
 *
 *  - cancelled / refunded / failed          → cancelled (never move to active)
 *  - no start time                          → unscheduled
 *  - completed                              → past
 *  - now < start                            → upcoming
 *  - start ≤ now < effective end            → live
 *  - now ≥ effective end                    → past
 *
 * effective end = end_datetime, else start + default duration for the
 * subcategory (hotels: check-in + 1 day). No midnight assumptions.
 */
final class BookingLifecycle
{
    public const CANCELLED_STATUSES = ['cancelled', 'refunded', 'failed'];

    /** Statuses the scheduler may move to active / completed. */
    public const SCHEDULED_STATUSES = ['confirmed', 'modified'];

    /** @param  array<string, int>  $durations  minutes, keyed by subcategory + 'default' */
    public function __construct(private readonly array $durations) {}

    public static function fromConfig(): self
    {
        return new self((array) config('booking.default_durations'));
    }

    public function durationMinutes(?string $subcategory): int
    {
        return (int) ($this->durations[$subcategory ?? ''] ?? $this->durations['default'] ?? 120);
    }

    public function effectiveEnd(?CarbonInterface $start, ?CarbonInterface $end, ?string $subcategory): ?CarbonImmutable
    {
        if ($end !== null) {
            return CarbonImmutable::instance($end)->utc();
        }

        return $start === null ? null : CarbonImmutable::instance($start)->utc()->addMinutes($this->durationMinutes($subcategory));
    }

    public function timeline(BookingStatus|string $status, ?CarbonInterface $start, ?CarbonInterface $end, ?string $subcategory, ?CarbonInterface $now = null): BookingTimeline
    {
        $status = $status instanceof BookingStatus ? $status->value : $status;
        $now = CarbonImmutable::instance($now ?? now())->utc();

        if (in_array($status, self::CANCELLED_STATUSES, true)) {
            return BookingTimeline::Cancelled;
        }
        if ($start === null) {
            return BookingTimeline::Unscheduled;
        }
        if ($status === BookingStatus::Completed->value) {
            return BookingTimeline::Past;
        }
        if ($now->lt($start)) {
            return BookingTimeline::Upcoming;
        }

        return $now->lt($this->effectiveEnd($start, $end, $subcategory)) ? BookingTimeline::Live : BookingTimeline::Past;
    }

    public function timelineFor(Booking $booking, ?CarbonInterface $now = null): BookingTimeline
    {
        return $this->timeline($booking->booking_status, $booking->start_datetime, $booking->end_datetime, $booking->subcategory, $now);
    }

    /** Status the scheduler should move the booking to, or null. */
    public function targetStatus(Booking $booking, ?CarbonInterface $now = null): ?BookingStatus
    {
        $status = $booking->booking_status->value;
        if ($booking->start_datetime === null || ! in_array($status, [...self::SCHEDULED_STATUSES, 'active'], true)) {
            return null;
        }

        return match ($this->timelineFor($booking, $now)) {
            BookingTimeline::Live => $status === 'active' ? null : BookingStatus::Active,
            BookingTimeline::Past => BookingStatus::Completed,
            default => null,
        };
    }

    /** SQL equivalent of timeline(); used by Booking::scopeTimeline. */
    public function applyTimelineScope(Builder $query, BookingTimeline $timeline, ?CarbonInterface $now = null): Builder
    {
        $now = CarbonImmutable::instance($now ?? now())->utc();
        $notCancelled = fn (Builder $q) => $q->whereNotIn('booking_status', self::CANCELLED_STATUSES);

        return match ($timeline) {
            BookingTimeline::Cancelled => $query->whereIn('booking_status', self::CANCELLED_STATUSES),
            BookingTimeline::Unscheduled => $query->where($notCancelled)->whereNull('start_datetime'),
            BookingTimeline::Upcoming => $query->where($notCancelled)
                ->where('booking_status', '!=', 'completed')
                ->where('start_datetime', '>', $now),
            BookingTimeline::Live => $query->where($notCancelled)
                ->where('booking_status', '!=', 'completed')
                ->where('start_datetime', '<=', $now)
                ->where(fn (Builder $q) => $this->endsAfter($q, $now)),
            BookingTimeline::Past => $query->where($notCancelled)
                ->whereNotNull('start_datetime')
                ->where(fn (Builder $q) => $q->where('booking_status', 'completed')
                    ->orWhere(fn (Builder $q) => $q->where('start_datetime', '<=', $now)
                        ->whereNot(fn (Builder $q) => $this->endsAfter($q, $now)))),
        };
    }

    /**
     * effective_end > now, portable across MySQL/SQLite without date functions:
     * start + d > now  ⇔  start > now − d, grouped by distinct default duration.
     */
    private function endsAfter(Builder $q, CarbonImmutable $now): Builder
    {
        $sub = DB::raw("COALESCE(subcategory, '')");
        $groups = [];
        foreach ($this->durations as $key => $minutes) {
            if ($key !== 'default') {
                $groups[(int) $minutes][] = $key;
            }
        }
        $listed = array_merge(...array_values($groups ?: [[]]));

        return $q->where(fn (Builder $q) => $q->whereNotNull('end_datetime')->where('end_datetime', '>', $now))
            ->orWhere(function (Builder $q) use ($groups, $listed, $now, $sub) {
                $q->whereNull('end_datetime')->where(function (Builder $q) use ($groups, $listed, $now, $sub) {
                    foreach ($groups as $minutes => $subs) {
                        $q->orWhere(fn (Builder $q) => $q->whereIn($sub, $subs)->where('start_datetime', '>', $now->subMinutes($minutes)));
                    }
                    $q->orWhere(fn (Builder $q) => $q->whereNotIn($sub, $listed ?: ['__none__'])
                        ->where('start_datetime', '>', $now->subMinutes($this->durationMinutes(null))));
                });
            });
    }
}
