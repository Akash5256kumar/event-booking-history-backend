<?php

use App\Http\Controllers\CalendarController;
use App\Http\Controllers\GoogleCalendarController;
use Illuminate\Support\Facades\Route;

Route::get('oauth/google-calendar/callback', [GoogleCalendarController::class, 'callback'])->middleware('throttle:webhooks')->name('v1.oauth.google-calendar.callback');

Route::middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
    Route::get('calendar', [CalendarController::class, 'index']);
    Route::get('calendars', [CalendarController::class, 'calendars']);
    Route::post('calendars/google/connect', [GoogleCalendarController::class, 'connect'])->middleware('throttle:sync');
    Route::post('calendars/{id}/sync', [GoogleCalendarController::class, 'sync'])->whereNumber('id')->middleware('throttle:sync');
    Route::delete('calendars/{id}', [GoogleCalendarController::class, 'disconnect'])->whereNumber('id');
});
