<?php

use App\Http\Controllers\EventsController as Events;
use Illuminate\Support\Facades\Route;

Route::prefix('events')->middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
    Route::get('/', [Events::class, 'index']);
    Route::get('search', [Events::class, 'index']);
    foreach (['trending', 'upcoming', 'recommended', 'new', 'professional'] as $section) {
        Route::get($section, [Events::class, 'index'])->defaults('section', $section);
    }
    Route::get('categories', [Events::class, 'categories']);
    Route::get('cities', [Events::class, 'cities']);
    Route::get('states', [Events::class, 'states']);
    Route::get('nearby', [Events::class, 'nearby']);
    Route::get('{id}', [Events::class, 'show'])->whereNumber('id');
});
