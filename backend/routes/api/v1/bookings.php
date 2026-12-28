<?php

use App\Http\Controllers\BookingsController as Bookings;
use Illuminate\Support\Facades\Route;

Route::prefix('bookings')->middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
    Route::get('/', [Bookings::class, 'index']);
    Route::post('/', [Bookings::class, 'store']);
    Route::get('search', [Bookings::class, 'index']);
    Route::get('upcoming', [Bookings::class, 'index'])->defaults('timeline', 'upcoming');
    Route::get('active', [Bookings::class, 'index'])->defaults('timeline', 'live');
    Route::get('past', [Bookings::class, 'index'])->defaults('timeline', 'past');
    Route::get('summary', [Bookings::class, 'summary']);
    Route::get('providers', [Bookings::class, 'providers']);
    Route::whereNumber('id')->group(function (): void {
        Route::get('{id}', [Bookings::class, 'show']);
        Route::patch('{id}', [Bookings::class, 'update']);
        Route::delete('{id}', [Bookings::class, 'destroy']);
        Route::get('{id}/documents', [Bookings::class, 'documents']);
        Route::get('{id}/history', [Bookings::class, 'history']);
        Route::post('{id}/confirm', [Bookings::class, 'confirm']);
        Route::post('{id}/dismiss', [Bookings::class, 'dismiss']);
    });
});
