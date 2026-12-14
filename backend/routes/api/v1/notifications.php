<?php

use App\Http\Controllers\NotificationsController as Notifications;
use Illuminate\Support\Facades\Route;

Route::middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
    Route::get('notifications', [Notifications::class, 'index']);
    Route::put('notifications/{id}/read', [Notifications::class, 'read'])->whereNumber('id');
    Route::post('notifications/read-all', [Notifications::class, 'readAll']);
    Route::get('reminders', [Notifications::class, 'reminders']);
    Route::post('reminders', [Notifications::class, 'createReminder']);
    Route::put('reminders/{id}', [Notifications::class, 'updateReminder'])->whereNumber('id');
    Route::delete('reminders/{id}', [Notifications::class, 'deleteReminder'])->whereNumber('id');
});
