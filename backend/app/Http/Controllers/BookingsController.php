<?php

namespace App\Http\Controllers;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Enums\BookingSubcategory;
use App\Enums\BookingTimeline;
use App\Http\Resources\BookingResource;
use App\Http\Resources\DocumentResource;
use App\Models\Booking;
use App\Models\BookingSource;
use App\Models\BookingStatusHistory;
use App\Models\UserReminder;
use App\Services\Bookings\BookingUpsertService;
use App\Services\Bookings\ManualBookingService;
use App\Support\ApiResponse;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class BookingsController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'timeline' => ['sometimes', Rule::enum(BookingTimeline::class)],
            'category' => ['sometimes', Rule::enum(BookingCategory::class)],
            'subcategory' => ['sometimes', Rule::enum(BookingSubcategory::class)],
            'status' => ['sometimes', Rule::enum(BookingStatus::class)],
            'provider' => 'sometimes|string|max:255',
            'from' => 'sometimes|date_format:Y-m-d',
            'to' => ['sometimes', 'date_format:Y-m-d', ...($request->filled('from') ? ['after_or_equal:from'] : [])],
            'q' => 'sometimes|string|max:120',
            'sort' => 'sometimes|in:start_asc,start_desc,created_desc',
            'page' => 'sometimes|integer|min:1',
            'per_page' => 'sometimes|integer|min:1|max:50',
        ]);
        $query = $this->listing($request);
        $timeline = $request->route()->defaults['timeline'] ?? $data['timeline'] ?? null;
        if ($timeline !== null) {
            $query->timeline($timeline);
        }
        foreach (['category' => 'category', 'subcategory' => 'subcategory', 'status' => 'booking_status', 'provider' => 'provider'] as $filter => $column) {
            if (isset($data[$filter])) {
                $query->where($column, $data[$filter]);
            }
        }
        if (isset($data['from'])) {
            $query->whereDate('start_datetime', '>=', $data['from']);
        }
        if (isset($data['to'])) {
            $query->whereDate('start_datetime', '<=', $data['to']);
        }
        if (isset($data['q'])) {
            $term = '%'.$data['q'].'%';
            $query->where(fn (Builder $bookings) => $bookings->whereLike('title', $term)->orWhereLike('booking_reference', $term)->orWhereLike('provider', $term));
        }
        match ($data['sort'] ?? ($timeline === 'past' ? 'start_desc' : 'start_asc')) {
            'created_desc' => $query->latest(),
            'start_desc' => $query->orderByDesc('start_datetime'),
            default => $query->orderByRaw('start_datetime IS NULL')->orderBy('start_datetime'),
        };

        return ApiResponse::paginated($query->orderByDesc('id')->paginate($data['per_page'] ?? 20), BookingResource::class);
    }

    public function summary(Request $request): JsonResponse
    {
        $query = Booking::query()->ownedBy($request->user());
        $now = now();
        $next = $this->listing($request)->timeline(BookingTimeline::Upcoming, $now)->where('needs_verification', false)
            ->orderBy('start_datetime')->first();
        $recent = BookingStatusHistory::query()->whereIn('booking_id', (clone $query)->select('id'))
            ->with('booking:id,title,category,subcategory,provider,start_datetime')->latest('id')->limit(8)->get()
            ->map(fn (BookingStatusHistory $history) => [
                'booking_id' => $history->booking_id, 'title' => $history->booking->title,
                'category' => $history->booking->category->value, 'subcategory' => $history->booking->subcategory,
                'provider' => $history->booking->provider,
                'start_datetime' => $history->booking->start_datetime?->toIso8601String(),
                'from_status' => $history->from_status, 'to_status' => $history->to_status, 'reason' => $history->reason,
                'changed_at' => $history->created_at?->toIso8601String(),
            ]);

        return ApiResponse::success([
            'total' => (clone $query)->count(),
            'upcoming' => (clone $query)->timeline(BookingTimeline::Upcoming, $now)->count(),
            'active' => (clone $query)->timeline(BookingTimeline::Live, $now)->count(),
            'past' => (clone $query)->timeline(BookingTimeline::Past, $now)->count(),
            'cancelled' => (clone $query)->timeline(BookingTimeline::Cancelled, $now)->count(),
            'needs_verification' => (clone $query)->where('needs_verification', true)->count(),
            'next_booking' => $next ? (new BookingResource($next))->resolve() : null,
            'recent_updates' => $recent,
        ]);
    }

    public function providers(Request $request): JsonResponse
    {
        return ApiResponse::success($request->user()->bookings()->whereNotNull('provider')->distinct()->orderBy('provider')->pluck('provider'));
    }

    public function show(Request $request, int $id): JsonResponse
    {
        return $this->detail($this->listing($request)->findOrFail($id));
    }

    public function documents(Request $request, int $id): JsonResponse
    {
        $booking = $request->user()->bookings()->findOrFail($id);

        return ApiResponse::success(DocumentResource::collection($booking->documents()->get()));
    }

    public function history(Request $request, int $id): JsonResponse
    {
        return ApiResponse::success($request->user()->bookings()->findOrFail($id)->statusHistory()->get()
            ->map($this->historyItem(...)));
    }

    /** Add a booking or event by hand (POST /bookings); every field is optional. */
    public function store(Request $request, ManualBookingService $service): JsonResponse
    {
        $booking = $service->create($request->user(), $request->validate(ManualBookingService::rules()));

        return $this->detail($this->listing($request)->findOrFail($booking->id))->setStatusCode(201);
    }

    /** Edit any of the person's bookings (PATCH /bookings/{id}); only the fields sent change. */
    public function update(Request $request, int $id, ManualBookingService $service): JsonResponse
    {
        $data = $request->validate(ManualBookingService::rules());
        DB::transaction(fn () => $service->update($request->user()->bookings()->lockForUpdate()->findOrFail($id), $request->user(), $data));

        return $this->show($request, $id);
    }

    public function destroy(Request $request, int $id, ManualBookingService $service): JsonResponse
    {
        DB::transaction(fn () => $service->delete($request->user()->bookings()->lockForUpdate()->findOrFail($id), $request->user()));

        return ApiResponse::success();
    }

    public function confirm(Request $request, int $id, BookingUpsertService $service): JsonResponse
    {
        DB::transaction(fn () => $service->confirmByUser($request->user()->bookings()->lockForUpdate()->findOrFail($id), $request->user()));

        return $this->show($request, $id);
    }

    public function dismiss(Request $request, int $id, BookingUpsertService $service): JsonResponse
    {
        DB::transaction(fn () => $service->dismissByUser($request->user()->bookings()->lockForUpdate()->findOrFail($id), $request->user()));

        return ApiResponse::success();
    }

    private function listing(Request $request): Builder
    {
        return Booking::query()->ownedBy($request->user())->withCount(['documents', 'sources'])
            ->with(['latestChange', 'eventLinks' => fn ($query) => $query->orderByDesc('confidence')->orderBy('id')]);
    }

    private function detail(Booking $booking): JsonResponse
    {
        $booking->load(['latestChange', 'documents', 'statusHistory', 'reminders', 'sources.sourceRecord.sourceMessage.connectedAccount']);

        return ApiResponse::success([
            ...(new BookingResource($booking))->resolve(),
            'metadata' => (object) ($booking->metadata ?? []),
            'documents' => DocumentResource::collection($booking->documents)->resolve(),
            'status_history' => $booking->statusHistory->map($this->historyItem(...)),
            'reminders' => $booking->reminders->map(fn (UserReminder $reminder) => $reminder->only(['id', 'remindable_type', 'remindable_id', 'offset_minutes', 'remind_at', 'status', 'source'])),
            'sources' => $booking->sources->map(function (BookingSource $source): array {
                $message = $source->sourceRecord?->sourceMessage;

                return [
                    'id' => $source->id, 'source_type' => $source->sourceRecord?->source_type?->value,
                    'account_email' => $message?->connectedAccount?->email, 'subject' => $message?->subject,
                    'sender' => $message?->sender_email, 'received_at' => $message?->received_at?->toIso8601String(),
                    'relation' => $source->relation,
                ];
            }),
        ]);
    }

    private function historyItem(BookingStatusHistory $history): array
    {
        return [
            ...$history->only(['id', 'from_status', 'to_status', 'reason', 'changed_by', 'changes']),
            'created_at' => $history->created_at?->toIso8601String(),
        ];
    }
}
