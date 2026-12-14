<?php

namespace App\Services\Events;

use App\Enums\EventStatus;
use App\Integrations\Events\EventProviderException;
use App\Integrations\Events\EventProviderRegistry;
use App\Models\AppSetting;
use App\Models\Event;
use App\Models\IntegrationProvider;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Log;
use Throwable;

/** Runs one provider across the configured markets, then expiry and booking matching. */
class EventSyncService
{
    public const DEFAULT_WINDOW_DAYS = 90;

    public function __construct(
        private readonly EventProviderRegistry $registry,
        private readonly EventMarkets $markets,
        private readonly EventUpserter $upserter,
        private readonly EventChangeNotifier $changeNotifier,
        private readonly EventBookingMatcher $matcher,
    ) {}

    /**
     * @param  array<string, mixed>  $filters  optional single market override {country, city, category}
     */
    public function sync(string $providerKey, array $filters = []): EventSyncResult
    {
        $connector = $this->registry->get($providerKey);
        $provider = IntegrationProvider::query()->firstOrCreate(
            ['key' => $providerKey],
            ['name' => ucfirst($providerKey), 'type' => 'events', 'status' => 'pending_authorization'],
        );
        $result = new EventSyncResult($providerKey);

        if (! $provider->is_enabled) {
            $result->status = 'skipped';
            $provider->update(['status' => 'disabled', 'last_sync_status' => 'skipped', 'last_sync_message' => 'Provider disabled by an administrator.']);

            return $result;
        }

        if (! $connector->isConfigured()) {
            // Never fabricate events: an unconfigured connector is skipped and flagged.
            $result->status = 'skipped';
            $provider->update(['status' => 'pending_authorization', 'last_sync_status' => 'skipped', 'last_sync_message' => $result->summary()]);

            return $result;
        }

        $window = [
            'from' => now()->startOfHour(),
            'to' => now()->addDays((int) (AppSetting::get('events.sync_window_days') ?? self::DEFAULT_WINDOW_DAYS)),
        ];
        $markets = $providerKey === 'manual' ? [[]] : ($filters ? [$filters] : $this->markets->forProvider($providerKey));

        $touched = collect();
        $failedMarkets = 0;
        foreach ($markets as $market) {
            try {
                $raw = $connector->fetchEvents(array_merge($window, $market));
            } catch (EventProviderException $e) {
                $failedMarkets++;
                $result->errors[] = trim(($market['city'] ?? '').' '.($market['country'] ?? '')).': '.$e->getMessage();
                Log::warning('event_sync.market_failed', ['provider' => $providerKey, 'market' => $market, 'error' => $e->getMessage()]);

                continue;
            }
            $result->fetched += count($raw);
            foreach ($raw as $item) {
                try {
                    $outcome = $this->upserter->upsert($provider, $connector->normalize($item));
                } catch (Throwable $e) {
                    report($e);
                    $result->skipped++;

                    continue;
                }
                $this->record($result, $outcome, $touched);
            }
        }

        $result->expired = $this->expirePastEvents();
        $this->matcher->matchEvents($touched->unique('id')->values());

        if ($markets !== [] && $failedMarkets === count($markets)) {
            $result->status = 'failed';
        } elseif ($failedMarkets > 0) {
            $result->status = 'partial';
        }

        $provider->update([
            'status' => 'configured',
            'last_synced_at' => now(),
            'last_sync_status' => $result->status,
            'last_sync_message' => mb_substr($result->summary(), 0, 1000),
        ]);

        return $result;
    }

    /** Marks finished events as completed. Postponed/cancelled events keep their status. */
    public function expirePastEvents(): int
    {
        $active = [EventStatus::Scheduled->value, EventStatus::Rescheduled->value];
        $now = now();

        $withEnd = Event::query()->whereIn('event_status', $active)
            ->whereNotNull('end_datetime')->where('end_datetime', '<', $now)
            ->update(['event_status' => EventStatus::Completed->value, 'updated_at' => $now]);
        $withoutEnd = Event::query()->whereIn('event_status', $active)
            ->whereNull('end_datetime')->where('start_datetime', '<', $now->copy()->subHours(6))
            ->update(['event_status' => EventStatus::Completed->value, 'updated_at' => $now]);

        return $withEnd + $withoutEnd;
    }

    private function record(EventSyncResult $result, EventUpsertResult $outcome, Collection $touched): void
    {
        match ($outcome->action) {
            EventUpsertResult::CREATED => $result->created++,
            EventUpsertResult::UPDATED => $result->updated++,
            EventUpsertResult::LINKED => $result->linked++,
            default => $result->skipped++,
        };
        if ($outcome->event && $outcome->action !== EventUpsertResult::SKIPPED) {
            $touched->push($outcome->event);
        }
        if ($outcome->event && $outcome->action === EventUpsertResult::CREATED) {
            $this->changeNotifier->recommend($outcome->event);
        }
        if ($outcome->significantChange && $outcome->event) {
            $result->statusChanges++;
            $this->changeNotifier->handle($outcome->event, $outcome->previousStatus);
        }
    }
}
