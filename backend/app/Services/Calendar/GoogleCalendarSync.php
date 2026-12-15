<?php

namespace App\Services\Calendar;

use App\Events\Accounts\AccountReauthRequired;
use App\Models\CalendarEvent;
use App\Models\ConnectedAccount;
use App\Models\ConnectedCalendar;
use App\Support\ApiException;
use Carbon\CarbonImmutable;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;

class GoogleCalendarSync
{
    public function sync(ConnectedCalendar $calendar): void
    {
        $calendar->loadMissing(['connectedAccount.credential', 'user.profile']);
        $account = $calendar->connectedAccount;
        $credential = $account?->credential;
        if (! $calendar->sync_enabled || ! $account?->canSync() || $credential === null) {
            return;
        }
        if ($credential->isExpired()) {
            if (! $credential->refresh_token) {
                $this->requireReauth($account, 'missing_refresh_token');

                return;
            }
            $response = Http::asForm()->timeout(15)->post(config('integrations.gmail.token_url'), [
                'grant_type' => 'refresh_token', 'client_id' => config('services.google.client_id'),
                'client_secret' => config('services.google.client_secret'), 'refresh_token' => $credential->refresh_token,
            ]);
            if ($response->json('error') === 'invalid_grant') {
                $this->requireReauth($account, 'invalid_grant');

                return;
            }
            if (! $response->successful() || ! is_string($response->json('access_token'))) {
                throw ApiException::upstream('Could not refresh Google Calendar access.');
            }
            $credential->update(['access_token' => $response->json('access_token'), 'expires_at' => now()->addSeconds((int) $response->json('expires_in', 3600))]);
        }

        $from = now()->subDays(31)->startOfDay();
        $to = now()->addDays(90)->endOfDay();
        $pageToken = null;
        $entries = [];
        do {
            $response = Http::withToken($credential->access_token)->acceptJson()->timeout(20)
                ->get('https://www.googleapis.com/calendar/v3/calendars/'.rawurlencode($calendar->external_calendar_id).'/events', array_filter([
                    'timeMin' => $from->toIso8601String(), 'timeMax' => $to->toIso8601String(),
                    'singleEvents' => 'true', 'maxResults' => 250, 'pageToken' => $pageToken,
                ]));
            if (! $response->successful()) {
                throw ApiException::upstream('Could not read Google Calendar entries.');
            }
            foreach ($response->json('items', []) as $event) {
                $entries[] = $this->entry($event, $calendar, $response->json('timeZone') ?? $calendar->user->timezone());
            }
            $pageToken = $response->json('nextPageToken');
        } while (is_string($pageToken) && $pageToken !== '');

        DB::transaction(function () use ($calendar, $entries): void {
            $locked = ConnectedCalendar::query()->lockForUpdate()->find($calendar->id);
            if (! $locked?->sync_enabled) {
                return;
            }

            $locked->events()->delete();
            foreach (array_chunk(array_values(array_filter($entries)), 100) as $chunk) {
                CalendarEvent::query()->upsert($chunk, ['connected_calendar_id', 'external_event_id']);
            }
            $locked->update(['last_synced_at' => now()]);
        });
    }

    private function entry(array $event, ConnectedCalendar $calendar, string $timezone): ?array
    {
        $start = $event['start']['dateTime'] ?? $event['start']['date'] ?? null;
        if ($start === null || ! isset($event['id']) || ($event['status'] ?? '') === 'cancelled') {
            return null;
        }
        $end = $event['end']['dateTime'] ?? $event['end']['date'] ?? null;

        return [
            'connected_calendar_id' => $calendar->id, 'user_id' => $calendar->user_id,
            'external_event_id' => $event['id'], 'title' => mb_substr($event['summary'] ?? 'Calendar entry', 0, 255),
            'start_datetime' => CarbonImmutable::parse($start, $timezone)->utc()->toDateTimeString(),
            'end_datetime' => $end ? CarbonImmutable::parse($end, $timezone)->utc()->toDateTimeString() : null,
            'all_day' => isset($event['start']['date']), 'location' => isset($event['location']) ? mb_substr($event['location'], 0, 500) : null,
            'status' => $event['status'] ?? 'confirmed', 'etag' => $event['etag'] ?? null,
        ];
    }

    /** Stops syncing and tells the user to reconnect (same alert as Gmail / Outlook). */
    private function requireReauth(ConnectedAccount $account, string $reason): void
    {
        $account->update(['status' => 'reauth_required', 'sync_enabled' => false]);
        AccountReauthRequired::dispatch($account, $reason);
    }
}
