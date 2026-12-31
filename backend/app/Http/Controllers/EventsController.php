<?php

namespace App\Http\Controllers;

use App\Http\Resources\EventResource;
use App\Models\Event;
use App\Models\EventCategory;
use App\Support\ApiResponse;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Pagination\LengthAwarePaginator;

class EventsController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'country' => 'sometimes|regex:/^[A-Z]{2}$/D', 'state' => 'sometimes|string|max:120', 'city' => 'sometimes|string|max:120',
            'category' => 'sometimes|string|max:80', 'q' => 'sometimes|string|max:120',
            'from' => 'sometimes|date_format:Y-m-d',
            'to' => ['sometimes', 'date_format:Y-m-d', ...($request->filled('from') ? ['after_or_equal:from'] : [])],
            'min_price' => 'sometimes|numeric|min:0', 'max_price' => 'sometimes|numeric|min:0',
            'source' => 'sometimes|in:ticketmaster,predicthq,allevents,manual', 'interests_only' => 'sometimes|boolean',
            'per_page' => 'sometimes|integer|min:1|max:50', 'page' => 'sometimes|integer|min:1',
        ]);
        $section = $request->route()->defaults['section'] ?? null;
        $query = $this->forUser($request);
        foreach (['country', 'state', 'city'] as $field) {
            if (isset($data[$field])) {
                $query->where($field, $data[$field]);
            }
        }
        if (isset($data['from'])) {
            $query->whereDate('start_datetime', '>=', $data['from']);
        } elseif ($section !== null) {
            $query->where('start_datetime', '>=', now())->whereNotIn('event_status', ['cancelled', 'completed']);
        }
        if (isset($data['to'])) {
            $query->whereDate('start_datetime', '<=', $data['to']);
        }
        if (isset($data['category'])) {
            $query->whereRelation('category', 'slug', $data['category']);
        }
        if (isset($data['source'])) {
            $query->whereRelation('provider', 'key', $data['source']);
        }
        if (isset($data['min_price'])) {
            $query->where('ticket_price', '>=', $data['min_price']);
        }
        if (isset($data['max_price'])) {
            $query->where('ticket_price', '<=', $data['max_price']);
        }
        if (isset($data['q'])) {
            $term = '%'.$data['q'].'%';
            $query->where(fn (Builder $events) => $events->whereLike('title', $term)->orWhereLike('venue', $term)->orWhereLike('organizer', $term));
        }
        if ($section === 'professional') {
            $query->whereHas('category', fn ($category) => $category->whereIn('slug', ['business', 'technology', 'conferences', 'workshops', 'education']));
        }
        if ($section === 'recommended' || ($data['interests_only'] ?? false)) {
            $interests = $request->user()->interests()->pluck('event_categories.id');
            if ($interests->isNotEmpty() || ($data['interests_only'] ?? false)) {
                $query->whereIn('event_category_id', $interests);
            }
        }
        match ($section) {
            'new' => $query->orderByDesc('first_discovered_at'),
            'trending' => $query->orderByDesc('popularity_score')->withCount('sources')->orderByDesc('sources_count'),
            default => $query,
        };

        return ApiResponse::paginated($query->orderBy('start_datetime')->orderBy('id')->paginate($data['per_page'] ?? 20), EventResource::class);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        return ApiResponse::success(new EventResource($this->forUser($request)->findOrFail($id)));
    }

    public function categories(): JsonResponse
    {
        return ApiResponse::success(EventCategory::query()->where('is_active', true)->orderBy('sort_order')->orderBy('name')->get(['id', 'slug', 'name', 'icon']));
    }

    /**
     * Upcoming events around a point, nearest first, each with its distance. The point (which the
     * app rounds to about 1 km) is only used for this request and never saved. Events without
     * coordinates are included when they are in the city of the nearest located event.
     */
    public function nearby(Request $request): JsonResponse
    {
        $data = $request->validate([
            'lat' => 'required|numeric|between:-90,90', 'lng' => 'required|numeric|between:-180,180',
            'radius_km' => 'sometimes|integer|min:1|max:200', 'category' => 'sometimes|string|max:60', 'q' => 'sometimes|string|max:120',
            'per_page' => 'sometimes|integer|min:1|max:50', 'page' => 'sometimes|integer|min:1',
        ]);
        $lat = (float) $data['lat'];
        $lng = (float) $data['lng'];
        $radius = (int) ($data['radius_km'] ?? 25);
        $upcoming = fn (): Builder => $this->forUser($request)->where('start_datetime', '>=', now())
            ->whereNotIn('event_status', ['cancelled', 'completed'])
            ->when($data['category'] ?? null, fn (Builder $query, string $slug) => $query->whereRelation('category', 'slug', $slug))
            ->when($data['q'] ?? null, fn (Builder $query, string $q) => $query->where(fn (Builder $events) => $events
                ->whereLike('title', "%{$q}%")->orWhereLike('venue', "%{$q}%")->orWhereLike('organizer', "%{$q}%")));

        // A cheap bounding box in SQL, then the exact distance in PHP (works on MySQL and SQLite).
        $latDelta = $radius / 111.0;
        $lngDelta = $radius / max(1.0, 111.0 * cos(deg2rad($lat)));
        $located = $upcoming()->whereBetween('latitude', [$lat - $latDelta, $lat + $latDelta])
            ->whereBetween('longitude', [$lng - $lngDelta, $lng + $lngDelta])->limit(1000)->get()
            ->each(fn (Event $event) => $event->setAttribute('distance_km', round(self::distanceKm($lat, $lng, (float) $event->latitude, (float) $event->longitude), 1)))
            ->filter(fn (Event $event) => $event->distance_km <= $radius);

        $city = $located->sortBy('distance_km')->first()?->city;
        $unlocated = $city === null ? collect() : $upcoming()->where('city', $city)
            ->where(fn (Builder $query) => $query->whereNull('latitude')->orWhereNull('longitude'))->limit(200)->get();

        $events = $located->sortBy([['distance_km', 'asc'], ['start_datetime', 'asc']])->values()
            ->concat($unlocated->sortBy('start_datetime')->values());
        $perPage = (int) ($data['per_page'] ?? 20);
        $page = (int) ($data['page'] ?? 1);
        $paginator = new LengthAwarePaginator($events->forPage($page, $perPage)->values(), $events->count(), $perPage, $page);

        return ApiResponse::paginated($paginator, EventResource::class, 'OK', ['city' => $city, 'radius_km' => $radius]);
    }

    /** States that have upcoming events, busiest first within alphabetical order. */
    public function states(Request $request): JsonResponse
    {
        $data = $request->validate(['country' => 'sometimes|regex:/^[A-Z]{2}$/D']);

        return ApiResponse::success(Event::query()->where('start_datetime', '>=', now())->whereNotIn('event_status', ['cancelled', 'completed'])
            ->whereNotNull('state')->where('state', '!=', '')
            ->when($data['country'] ?? null, fn (Builder $query, string $country) => $query->where('country', $country))
            ->selectRaw('state, country, count(*) as events_count')->groupBy('state', 'country')->orderBy('state')->get());
    }

    /** Great-circle distance between two points, in kilometres. */
    private static function distanceKm(float $lat1, float $lng1, float $lat2, float $lng2): float
    {
        $dLat = deg2rad($lat2 - $lat1);
        $dLng = deg2rad($lng2 - $lng1);
        $a = sin($dLat / 2) ** 2 + cos(deg2rad($lat1)) * cos(deg2rad($lat2)) * sin($dLng / 2) ** 2;

        return 6371.0 * 2 * atan2(sqrt($a), sqrt(1 - $a));
    }

    public function cities(Request $request): JsonResponse
    {
        $data = $request->validate(['country' => 'sometimes|regex:/^[A-Z]{2}$/D', 'state' => 'sometimes|nullable|string|max:120', 'q' => 'sometimes|nullable|string|max:80']);
        $query = Event::query()->where('start_datetime', '>=', now())->whereNotIn('event_status', ['cancelled', 'completed'])->whereNotNull('city');
        if (isset($data['country'])) {
            $query->where('country', $data['country']);
        }
        if (filled($data['state'] ?? null)) {
            $query->where('state', $data['state']);
        }
        $search = trim((string) ($data['q'] ?? ''));
        if ($search === '') {
            return ApiResponse::success($query->selectRaw('city, state, country, count(*) as events_count')
                ->groupBy('city', 'state', 'country')->orderBy('city')->get());
        }

        // Type-ahead: cities starting with the text first, then ones containing it; busiest first.
        $like = str_replace(['%', '_', '\\'], '', mb_strtolower($search));
        if ($like === '') {
            return ApiResponse::success([]);
        }
        $cities = $query->whereRaw('LOWER(city) LIKE ?', ["%{$like}%"])
            ->selectRaw('city, state, country, count(*) as events_count')
            ->groupBy('city', 'state', 'country')->get()
            ->sortBy([
                fn ($a, $b) => (int) ! str_starts_with(mb_strtolower($a->city), mb_strtolower($search)) <=> (int) ! str_starts_with(mb_strtolower($b->city), mb_strtolower($search)),
                fn ($a, $b) => $b->events_count <=> $a->events_count,
                fn ($a, $b) => strcmp($a->city, $b->city),
            ])
            ->take(15)->values();

        return ApiResponse::success($cities);
    }

    private function forUser(Request $request): Builder
    {
        return Event::query()->with(['category', 'provider', 'bookingLinks' => fn ($links) => $links
            ->where('user_id', $request->user()->id)->whereHas('booking', fn ($booking) => $booking->ownedBy($request->user())
            ->whereIn('booking_status', ['confirmed', 'modified', 'active', 'completed'])->where('needs_verification', false))
            ->with('booking:id,booking_status')->orderByDesc('confidence')->orderBy('id')]);
    }
}
