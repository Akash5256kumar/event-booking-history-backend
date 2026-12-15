<?php

namespace App\Services\Events;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Models\Booking;
use App\Models\Event;
use App\Models\EventBooking;
use Illuminate\Support\Collection;

/**
 * Links a user's booking to a public event (spec §16.5). Reads bookings; only writes
 * `event_bookings`. A public event never becomes a booking and a booking is never altered.
 *
 * exact    — booking ticket/provider URL or metadata references the event's URL or external id.
 * probable — same normalised city, start within ±3h, title similarity ≥ 0.8, and an
 *            entertainment / sports / professional booking.
 */
class EventBookingMatcher
{
    public const PROBABLE_WINDOW_MINUTES = 180;

    public const MIN_SIMILARITY = 0.8;

    private const ELIGIBLE_STATUSES = [BookingStatus::Confirmed, BookingStatus::Active];

    private const PROBABLE_CATEGORIES = [BookingCategory::Entertainment, BookingCategory::Sports, BookingCategory::Professional];

    private const METADATA_KEYS = ['event_id', 'external_event_id', 'ticketmaster_event_id', 'predicthq_event_id', 'allevents_event_id', 'event_url', 'registration_url'];

    public function matchBooking(Booking $booking): ?EventBooking
    {
        if ($booking->trashed() || ! in_array($booking->booking_status, self::ELIGIBLE_STATUSES, true)) {
            // Auto links follow the booking; user-confirmed links are left to the user.
            EventBooking::query()->where('booking_id', $booking->id)->whereIn('match_type', ['exact', 'probable'])->delete();

            return null;
        }

        if ($event = $this->findExact($booking)) {
            return $this->link($event, $booking, 'exact', 1.0);
        }

        [$event, $score] = $this->findProbable($booking);
        if ($event) {
            return $this->link($event, $booking, 'probable', round(min(0.95, $score * 0.95), 3));
        }

        return null;
    }

    /** Re-run matching for bookings that could reference the given events (after an event sync). */
    public function matchEvents(Collection $events): int
    {
        $linked = 0;
        $seen = [];
        foreach ($events as $event) {
            $urls = array_values(array_filter([$event->registration_url, $event->source_url]));
            Booking::query()
                ->whereIn('booking_status', array_map(fn ($s) => $s->value, self::ELIGIBLE_STATUSES))
                ->where(function ($q) use ($event, $urls) {
                    $q->whereBetween('start_datetime', [
                        $event->start_datetime->copy()->subMinutes(self::PROBABLE_WINDOW_MINUTES),
                        $event->start_datetime->copy()->addMinutes(self::PROBABLE_WINDOW_MINUTES),
                    ]);
                    if ($urls) {
                        $q->orWhereIn('ticket_url', $urls)->orWhereIn('provider_url', $urls);
                    }
                })
                ->each(function (Booking $booking) use (&$seen, &$linked) {
                    if (isset($seen[$booking->id])) {
                        return;
                    }
                    $seen[$booking->id] = true;
                    $linked += $this->matchBooking($booking) ? 1 : 0;
                });
        }

        return $linked;
    }

    private function findExact(Booking $booking): ?Event
    {
        $urls = collect([$booking->ticket_url, $booking->provider_url]);
        $ids = collect();
        foreach (self::METADATA_KEYS as $key) {
            $value = data_get($booking->metadata, $key);
            if (is_scalar($value) && filled($value)) {
                str_starts_with((string) $value, 'http') ? $urls->push((string) $value) : $ids->push((string) $value);
            }
        }
        $urls = $urls->filter()->flatMap(fn ($u) => [$u, rtrim($u, '/'), rtrim($u, '/').'/'])->unique()->values();

        if ($urls->isNotEmpty() || $ids->isNotEmpty()) {
            $event = Event::query()
                ->where(function ($q) use ($urls, $ids) {
                    if ($urls->isNotEmpty()) {
                        $q->whereIn('registration_url', $urls)->orWhereIn('source_url', $urls);
                    }
                    if ($ids->isNotEmpty()) {
                        $q->orWhereIn('external_event_id', $ids)
                            ->orWhereHas('sources', fn ($s) => $s->whereIn('external_event_id', $ids));
                    }
                })
                ->orderBy('id')
                ->first();
            if ($event) {
                return $event;
            }
        }

        // A ticket URL that embeds a provider's event id (e.g. ticketmaster.com/.../event/{id}).
        if ($booking->start_datetime && $urls->isNotEmpty()) {
            return Event::query()
                ->whereBetween('start_datetime', [$booking->start_datetime->copy()->subDays(2), $booking->start_datetime->copy()->addDays(2)])
                ->get()
                ->first(fn (Event $e) => mb_strlen($e->external_event_id) >= 6
                    && $urls->contains(fn ($u) => str_contains($u, $e->external_event_id)));
        }

        return null;
    }

    /** @return array{0: ?Event, 1: float} */
    private function findProbable(Booking $booking): array
    {
        if (! $booking->start_datetime || ! in_array($booking->category, self::PROBABLE_CATEGORIES, true)) {
            return [null, 0.0];
        }

        $bookingCities = collect([$booking->location, $booking->destination, data_get($booking->metadata, 'city')])
            ->map(fn ($c) => TextMatch::city(is_string($c) ? $c : null))->filter()->unique();
        $addressKey = TextMatch::city(trim(($booking->venue ?? '').' '.($booking->address ?? ''))) ?? '';

        $best = null;
        $bestScore = 0.0;
        $candidates = Event::query()->whereBetween('start_datetime', [
            $booking->start_datetime->copy()->subMinutes(self::PROBABLE_WINDOW_MINUTES),
            $booking->start_datetime->copy()->addMinutes(self::PROBABLE_WINDOW_MINUTES),
        ])->get();

        foreach ($candidates as $event) {
            $eventCity = TextMatch::city($event->city);
            $sameCity = $eventCity !== null && ($bookingCities->contains($eventCity)
                || (mb_strlen($eventCity) >= 4 && str_contains($addressKey, $eventCity)));
            if (! $sameCity) {
                continue;
            }
            $score = TextMatch::similarity($booking->title, $event->title);
            if ($score >= self::MIN_SIMILARITY && $score > $bestScore) {
                [$best, $bestScore] = [$event, $score];
            }
        }

        return [$best, $bestScore];
    }

    private function link(Event $event, Booking $booking, string $type, float $confidence): EventBooking
    {
        $existing = EventBooking::query()->where('event_id', $event->id)->where('booking_id', $booking->id)->first();
        if ($existing && ($existing->match_type === 'user_confirmed' || ($existing->match_type === 'exact' && $type === 'probable'))) {
            return $existing;
        }

        // A booking maps to at most one event via automatic matching.
        EventBooking::query()->where('booking_id', $booking->id)->where('event_id', '!=', $event->id)
            ->whereIn('match_type', ['exact', 'probable'])->delete();

        return EventBooking::query()->updateOrCreate(
            ['event_id' => $event->id, 'booking_id' => $booking->id],
            ['user_id' => $booking->user_id, 'match_type' => $type, 'confidence' => $confidence],
        );
    }
}
