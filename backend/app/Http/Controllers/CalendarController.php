<?php

namespace App\Http\Controllers;

use App\Models\Booking;
use App\Models\CalendarEvent;
use App\Models\ConnectedCalendar;
use App\Models\Event;
use App\Support\ApiResponse;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class CalendarController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate(['from' => 'required|date_format:Y-m-d', 'to' => 'required|date_format:Y-m-d|after_or_equal:from']);
        $user = $request->user()->load('profile');
        $from = CarbonImmutable::parse($data['from'], $user->timezone());
        $to = CarbonImmutable::parse($data['to'], $user->timezone())->addDay();
        if ($from->addDays(92)->lt($to)) {
            throw ValidationException::withMessages(['to' => 'Select a range of at most 92 days.']);
        }
        $window = fn (Builder $query) => $query->where('start_datetime', '<', $to->utc())->where(
            fn (Builder $range) => $range->where('start_datetime', '>=', $from->utc())->orWhere('end_datetime', '>', $from->utc())
        );
        $bookings = $window($user->bookings()->getQuery())->where('user_id', $user->id)->where('needs_verification', false)
            ->whereIn('booking_status', ['confirmed', 'active', 'modified', 'completed'])->get()
            ->map(fn (Booking $booking) => $this->item('booking', $booking, $booking->category->value, $booking->booking_status->value, $booking->location, $booking->timeline->value));
        $events = $window(Event::query())->with('category')->whereNotIn('event_status', ['cancelled', 'completed'])
            ->when($user->preference?->event_city, fn (Builder $query, $city) => $query->where('city', $city))
            ->when($user->preference?->event_country, fn (Builder $query, $country) => $query->where('country', $country))
            ->get()->map(fn (Event $event) => $this->item('event', $event, $event->category?->slug, $event->event_status->value, $event->venue));
        $calendar = $window(CalendarEvent::query())->whereIn('connected_calendar_id', $user->calendars()->where('sync_enabled', true)->select('id'))->get()
            ->map(fn (CalendarEvent $entry) => $this->item('calendar_entry', $entry, location: $entry->location, allDay: $entry->all_day));

        return ApiResponse::success($bookings->toBase()->concat($events)->concat($calendar)->sortBy('start')->values());
    }

    public function calendars(Request $request): JsonResponse
    {
        return ApiResponse::success($request->user()->calendars()->with('connectedAccount:id,email,status')->get()
            ->map(fn (ConnectedCalendar $calendar) => [
                ...$calendar->only(['id', 'provider', 'name', 'sync_enabled', 'last_synced_at']),
                'email' => $calendar->connectedAccount?->email,
                'status' => $calendar->connectedAccount?->status->value,
            ]));
    }

    private function item(string $kind, Booking|Event|CalendarEvent $item, ?string $category = null, ?string $status = null, ?string $location = null, ?string $timeline = null, bool $allDay = false): array
    {
        return [
            'kind' => $kind, 'id' => $item->id, 'title' => $item->title,
            'start' => $item->start_datetime->toIso8601String(), 'end' => $item->end_datetime?->toIso8601String(), 'all_day' => $allDay,
            'category' => $category, 'status' => $status, 'location' => $location, 'timeline' => $timeline,
        ];
    }
}
