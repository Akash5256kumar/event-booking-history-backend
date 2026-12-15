<?php

namespace App\Http\Controllers;

use App\Enums\EventStatus;
use App\Models\AppSetting;
use App\Models\AuditLog;
use App\Models\ConnectedAccount;
use App\Models\Event;
use App\Models\EventCategory;
use App\Models\ExtractedData;
use App\Models\IntegrationProvider;
use App\Models\SyncLog;
use App\Models\User;
use App\Services\Events\EventChangeNotifier;
use App\Services\Events\EventSyncService;
use App\Services\Events\EventUpserter;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Validator;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\ValidationException;

class AdminController extends Controller
{
    public function overview(Request $request): JsonResponse
    {
        $query = match ($request->route()->defaults['resource']) {
            'users' => User::query()->select(['id', 'name', 'email', 'role', 'created_at', 'email_verified_at']),
            'connected-accounts' => ConnectedAccount::query()->select(['id', 'user_id', 'email', 'provider', 'status', 'last_synced_at', 'last_sync_status']),
            'sync-logs' => SyncLog::query()->select(['id', 'connected_account_id', 'provider', 'trigger', 'status', 'started_at', 'finished_at', 'messages_seen', 'messages_processed', 'error_code']),
            'failed-jobs' => DB::table('failed_jobs')->select(['id', 'uuid', 'connection', 'queue', 'failed_at']),
            'extraction-failures' => ExtractedData::query()->whereIn('status', ['invalid', 'failed', 'low_confidence'])
                ->select(['id', 'source_record_id', 'ai_provider', 'model', 'classification', 'confidence', 'status', 'created_at']),
            'event-providers' => IntegrationProvider::query()->where('type', 'events')->select(['id', 'key', 'name', 'status', 'is_enabled', 'last_synced_at', 'last_sync_status']),
            'event-categories' => EventCategory::query(),
            'events' => Event::query(),
            'settings' => AppSetting::query(),
            'audit-logs' => AuditLog::query(),
        };

        return ApiResponse::paginated($query->orderByDesc('id')->paginate(30), null);
    }

    public function retry(string $uuid): JsonResponse
    {
        if (! DB::table('failed_jobs')->where('uuid', $uuid)->exists()) {
            throw ApiException::notFound();
        }
        $result = Artisan::call('queue:retry', ['id' => [$uuid]]);
        if ($result !== 0) {
            throw new ApiException('QUEUE_RETRY_FAILED', 'The failed job could not be queued.', 503);
        }

        return ApiResponse::success(['queued' => true], 'Retry requested', 202);
    }

    public function syncProvider(string $key, EventSyncService $service): JsonResponse
    {
        return ApiResponse::success($service->sync($key)->toArray());
    }

    public function showCategory(int $id): JsonResponse
    {
        return ApiResponse::success(EventCategory::query()->findOrFail($id));
    }

    public function saveCategory(Request $request, ?int $id = null): JsonResponse
    {
        $category = $id === null ? new EventCategory : EventCategory::query()->findOrFail($id);
        $data = $request->validate([
            'slug' => [$id === null ? 'required' : 'sometimes', 'required', 'string', 'alpha_dash:ascii', 'max:60', Rule::unique('event_categories')->ignore($category)],
            'name' => [$id === null ? 'required' : 'sometimes', 'required', 'string', 'max:80'],
            'icon' => 'nullable|string|max:40', 'sort_order' => 'sometimes|integer|min:0|max:65535',
            'is_active' => 'sometimes|boolean', 'is_professional' => 'sometimes|boolean',
        ]);
        $category->fill($data)->save();

        return $id === null ? ApiResponse::created($category) : ApiResponse::success($category);
    }

    public function removeCategory(int $id): JsonResponse
    {
        EventCategory::query()->findOrFail($id)->update(['is_active' => false]);

        return ApiResponse::success();
    }

    public function showEvent(int $id): JsonResponse
    {
        return ApiResponse::success(Event::query()->findOrFail($id));
    }

    public function saveEvent(Request $request, EventUpserter $upserter, EventChangeNotifier $notifier, ?int $id = null): JsonResponse
    {
        $provider = $this->manualProvider();
        $event = $id === null ? null : $provider->events()->with('category')->findOrFail($id);
        $data = $this->eventData($request->all());
        $result = $upserter->upsert($provider, [...$data, 'external_event_id' => $event?->external_event_id ?? (string) Str::uuid()]);
        $notifier->afterUpsert($result);

        return $id === null ? ApiResponse::created($result->event) : ApiResponse::success($result->event);
    }

    public function removeEvent(int $id, EventChangeNotifier $notifier): JsonResponse
    {
        $event = $this->manualProvider()->events()->findOrFail($id);
        $notifier->removed($event);
        $event->delete();

        return ApiResponse::success();
    }

    public function import(Request $request, EventUpserter $upserter, EventChangeNotifier $notifier): JsonResponse
    {
        $request->validate(['file' => 'required|file|mimes:csv,txt|max:1024']);
        $file = $request->file('file')->openFile();
        $header = $file->fgetcsv(',', '"', '');
        if (! is_array($header) || count($header) !== count(array_unique($header)) || ! in_array('external_event_id', $header, true)) {
            throw ValidationException::withMessages(['file' => 'Provide a CSV header with a unique external_event_id column.']);
        }
        $rows = [];
        while (! $file->eof()) {
            $row = $file->fgetcsv(',', '"', '');
            if ($row === false || $row === [null]) {
                continue;
            }
            if (count($rows) >= 500 || count($row) !== count($header)) {
                throw ValidationException::withMessages(['file' => 'Use at most 500 rows, with each row matching the header.']);
            }
            $raw = array_filter(array_combine($header, $row), fn ($value) => $value !== null && $value !== '');
            $identity = Validator::make($raw, ['external_event_id' => 'required|string|max:191'])->validate();
            $rows[] = $identity + $this->eventData($raw);
        }
        $provider = $this->manualProvider();
        $outcomes = DB::transaction(fn () => array_map(fn ($row) => $upserter->upsert($provider, $row), $rows));
        // Notify only once the import is committed.
        foreach ($outcomes as $outcome) {
            $notifier->afterUpsert($outcome);
        }

        return ApiResponse::success(['imported' => count($rows)]);
    }

    public function updateSettings(Request $request): JsonResponse
    {
        $data = $request->validate(['event_sync_window_days' => 'required|integer|min:1|max:365']);
        $setting = AppSetting::query()->updateOrCreate(['key' => 'events.sync_window_days'], ['value' => (int) $data['event_sync_window_days']]);

        return ApiResponse::success($setting);
    }

    private function eventData(array $raw): array
    {
        $data = Validator::make($raw, [
            'title' => 'required|string|max:255', 'description' => 'nullable|string|max:16000',
            'organizer' => 'nullable|string|max:255', 'start_datetime' => 'required|date',
            'end_datetime' => 'nullable|date|after_or_equal:start_datetime', 'timezone' => 'required|timezone',
            'venue' => 'nullable|string|max:255', 'address' => 'nullable|string|max:500',
            'city' => 'nullable|string|max:120', 'state' => 'nullable|string|max:120', 'country' => 'nullable|regex:/^[A-Z]{2}$/D',
            'category_slug' => 'nullable|exists:event_categories,slug',
            'latitude' => 'nullable|numeric|between:-90,90', 'longitude' => 'nullable|numeric|between:-180,180',
            'registration_url' => 'nullable|url:https|max:1000', 'image_url' => 'nullable|url:https|max:1000',
            'source_url' => 'nullable|url:https|max:1000',
            'ticket_price' => 'nullable|numeric|min:0|max:9999999999.99', 'ticket_price_max' => 'nullable|numeric|min:0|max:9999999999.99',
            'currency' => 'nullable|regex:/^[A-Z]{3}$/D', 'event_status' => ['sometimes', Rule::enum(EventStatus::class)],
        ])->validate();
        $data['start_datetime'] = CarbonImmutable::parse($data['start_datetime'], $data['timezone'])->utc();
        $data['end_datetime'] = empty($data['end_datetime']) ? null : CarbonImmutable::parse($data['end_datetime'], $data['timezone'])->utc();

        return $data;
    }

    private function manualProvider(): IntegrationProvider
    {
        return IntegrationProvider::query()->firstOrCreate(['key' => 'manual'], ['name' => 'Manual', 'type' => 'events', 'status' => 'configured']);
    }
}
