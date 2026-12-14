<?php

namespace App\Http\Controllers;

use App\Enums\BookingCategory;
use App\Enums\UsageType;
use App\Http\Resources\PreferencesResource;
use App\Http\Resources\UserResource;
use App\Models\UserDevice;
use App\Services\Auth\PreferenceService;
use App\Services\Privacy\AccountDeletionService;
use App\Services\Privacy\DataExportService;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;

class ProfileController extends Controller
{
    public function update(Request $request): JsonResponse
    {
        $data = $request->validate([
            'name' => 'sometimes|required|string|max:120',
            'phone' => 'nullable|string|max:32',
            'city' => 'nullable|string|max:120',
            'state' => 'nullable|string|max:120',
            'country' => 'sometimes|required|regex:/^[A-Z]{2}$/D',
            'timezone' => 'sometimes|required|timezone',
            'usage_type' => ['sometimes', 'required', Rule::enum(UsageType::class)],
            'organization' => 'nullable|string|max:160',
            'job_title' => 'nullable|string|max:160',
        ]);
        $user = $request->user();
        DB::transaction(function () use ($user, $data): void {
            $user->update(Arr::only($data, ['name']));
            $user->profile()->updateOrCreate([], Arr::except($data, ['name']));
        });

        return ApiResponse::success(new UserResource($user->load('profile')));
    }

    public function export(Request $request, DataExportService $export): JsonResponse
    {
        return ApiResponse::success($export->export($request->user()))->header('Cache-Control', 'no-store');
    }

    public function delete(Request $request, AccountDeletionService $deletion): JsonResponse
    {
        $user = $request->user();
        $request->validate(['confirm' => 'required|in:DELETE', 'password' => $user->password === null ? 'nullable' : 'required|current_password:sanctum']);
        $deletion->delete($user);

        return ApiResponse::success();
    }

    public function preferences(Request $request): JsonResponse
    {
        return ApiResponse::success(new PreferencesResource($request->user()->load(['profile', 'preference', 'interests'])));
    }

    public function updatePreferences(Request $request, PreferenceService $preferences): JsonResponse
    {
        $notifications = implode(',', array_keys(PreferenceService::defaultNotifications()));
        $categories = implode(',', array_column(BookingCategory::cases(), 'value'));
        $data = $request->validate([
            'usage_type' => ['sometimes', 'required', Rule::enum(UsageType::class)],
            'interests' => 'array|max:30',
            'interests.*' => 'string|distinct|exists:event_categories,slug',
            'event_country' => 'nullable|regex:/^[A-Z]{2}$/D',
            'event_city' => 'nullable|string|max:120',
            'notifications' => 'array:'.$notifications,
            'notifications.*' => 'boolean',
            'default_reminder_offsets' => 'array|max:10',
            'default_reminder_offsets.*' => 'integer|min:0|max:43200|distinct',
            'category_reminder_offsets' => 'array:'.$categories,
            'category_reminder_offsets.*' => 'array|max:10',
            'category_reminder_offsets.*.*' => 'integer|min:0|max:43200',
            'calendar_sync_enabled' => 'boolean',
            'onboarding_completed' => 'boolean',
        ]);
        $preferences->update($request->user(), $data);

        return $this->preferences($request);
    }

    public function registerDevice(Request $request): JsonResponse
    {
        $data = $request->validate([
            'fcm_token' => 'required|string|max:4096',
            'platform' => 'required|in:android,ios',
            'device_name' => 'nullable|string|max:120',
            'app_version' => 'nullable|string|max:32',
        ]);
        UserDevice::query()->upsert([array_replace([
            'device_name' => null, 'app_version' => null,
        ], $data, [
            'token_hash' => UserDevice::hashToken($data['fcm_token']),
            'user_id' => $request->user()->id,
            'last_seen_at' => now(),
        ])], ['token_hash']);

        return ApiResponse::success();
    }

    public function deleteDevice(Request $request): JsonResponse
    {
        $data = $request->validate(['fcm_token' => 'required|string|max:4096']);
        $request->user()->devices()->where('token_hash', UserDevice::hashToken($data['fcm_token']))->delete();

        return ApiResponse::success();
    }
}
