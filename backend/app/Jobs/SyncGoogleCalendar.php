<?php

namespace App\Jobs;

use App\Models\ConnectedCalendar;
use App\Services\Calendar\GoogleCalendarSync;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldBeUnique;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;

class SyncGoogleCalendar implements ShouldBeUnique, ShouldQueue
{
    use Dispatchable, Queueable;

    public int $tries = 3;

    public int $uniqueFor = 600;

    public function __construct(public readonly int $calendarId) {}

    public function uniqueId(): string
    {
        return (string) $this->calendarId;
    }

    public function backoff(): array
    {
        return [30, 120];
    }

    public function handle(GoogleCalendarSync $sync): void
    {
        $calendar = ConnectedCalendar::query()->find($this->calendarId);
        if ($calendar !== null) {
            $sync->sync($calendar);
        }
    }
}
