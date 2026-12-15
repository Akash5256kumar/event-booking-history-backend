<?php

namespace App\Http\Controllers;

use App\Http\Resources\EventResource;
use App\Models\Event;
use App\Models\EventCategory;
use App\Support\ApiResponse;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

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

    public function cities(Request $request): JsonResponse
    {
        $data = $request->validate(['country' => 'sometimes|regex:/^[A-Z]{2}$/D']);
        $query = Event::query()->where('start_datetime', '>=', now())->whereNotIn('event_status', ['cancelled', 'completed'])->whereNotNull('city');
        if (isset($data['country'])) {
            $query->where('country', $data['country']);
        }

        return ApiResponse::success($query->selectRaw('city, state, country, count(*) as events_count')
            ->groupBy('city', 'state', 'country')->orderBy('city')->get());
    }

    private function forUser(Request $request): Builder
    {
        return Event::query()->with(['category', 'provider', 'bookingLinks' => fn ($links) => $links
            ->where('user_id', $request->user()->id)->whereHas('booking', fn ($booking) => $booking->ownedBy($request->user())
            ->whereIn('booking_status', ['confirmed', 'modified', 'active', 'completed'])->where('needs_verification', false))
            ->with('booking:id,booking_status')->orderByDesc('confidence')->orderBy('id')]);
    }
}
