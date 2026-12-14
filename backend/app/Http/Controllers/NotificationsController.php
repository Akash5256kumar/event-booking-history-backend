<?php

namespace App\Http\Controllers;

use App\Models\UserNotification;
use App\Models\UserReminder;
use App\Services\Reminders\ReminderService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class NotificationsController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate(['unread_only' => 'sometimes|boolean', 'page' => 'sometimes|integer|min:1']);
        $query = $request->user()->appNotifications()->latest('id');
        if ($data['unread_only'] ?? false) {
            $query->whereNull('read_at');
        }
        $page = $query->paginate(20)->through($this->notification(...));

        return ApiResponse::paginated($page, null, extraMeta: [
            'unread_count' => $request->user()->appNotifications()->whereNull('read_at')->count(),
        ]);
    }

    public function read(Request $request, int $id): JsonResponse
    {
        $notification = $request->user()->appNotifications()->findOrFail($id);
        if ($notification->read_at === null) {
            $notification->update(['read_at' => now()]);
        }

        return ApiResponse::success($this->notification($notification));
    }

    public function readAll(Request $request): JsonResponse
    {
        $request->user()->appNotifications()->whereNull('read_at')->update(['read_at' => now()]);

        return ApiResponse::success();
    }

    public function reminders(Request $request): JsonResponse
    {
        $data = $request->validate(['remindable_type' => 'sometimes|in:booking,event', 'remindable_id' => 'sometimes|integer|min:1']);
        $reminders = $request->user()->reminders()->where($data)->orderBy('remind_at')->get();

        return ApiResponse::success($reminders->map($this->reminder(...)));
    }

    public function createReminder(Request $request, ReminderService $service): JsonResponse
    {
        $data = $request->validate([
            'remindable_type' => 'required|in:booking,event', 'remindable_id' => 'required|integer|min:1',
            'offset_minutes' => 'required|integer|min:0|max:43200',
        ]);
        $reminder = $service->create($request->user(), $data['remindable_type'], $data['remindable_id'], $data['offset_minutes']);

        return ApiResponse::created($this->reminder($reminder));
    }

    public function updateReminder(Request $request, int $id, ReminderService $service): JsonResponse
    {
        $data = $request->validate(['offset_minutes' => 'required|integer|min:0|max:43200']);
        $reminder = $service->updateOffset($request->user()->reminders()->findOrFail($id), $data['offset_minutes']);

        return ApiResponse::success($this->reminder($reminder));
    }

    public function deleteReminder(Request $request, int $id, ReminderService $service): JsonResponse
    {
        $service->delete($request->user()->reminders()->findOrFail($id));

        return ApiResponse::success();
    }

    private function notification(UserNotification $notification): array
    {
        return [
            ...$notification->only(['id', 'type', 'title', 'body', 'data']),
            'read_at' => $notification->read_at?->toIso8601String(),
            'created_at' => $notification->created_at?->toIso8601String(),
        ];
    }

    private function reminder(UserReminder $reminder): array
    {
        return [
            ...$reminder->only(['id', 'remindable_type', 'remindable_id', 'offset_minutes', 'source']),
            'status' => $reminder->status->value, 'remind_at' => $reminder->remind_at->toIso8601String(),
        ];
    }
}
