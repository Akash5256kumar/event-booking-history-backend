<?php

use App\Http\Controllers\AdminController as Admin;
use App\Http\Middleware\AuditAdminRequest;
use Illuminate\Support\Facades\Route;

Route::prefix('admin')->middleware(['auth:sanctum', 'throttle:api', 'admin', AuditAdminRequest::class])->group(function (): void {
    foreach (['users', 'connected-accounts', 'sync-logs', 'failed-jobs', 'extraction-failures', 'event-providers', 'event-categories', 'events', 'settings', 'audit-logs'] as $resource) {
        Route::get($resource, [Admin::class, 'overview'])->defaults('resource', $resource);
    }
    Route::post('failed-jobs/{uuid}/retry', [Admin::class, 'retry'])->whereUuid('uuid');
    Route::post('event-providers/{key}/sync', [Admin::class, 'syncProvider'])->whereIn('key', ['ticketmaster', 'predicthq', 'allevents', 'manual']);
    Route::post('event-categories', [Admin::class, 'saveCategory']);
    Route::get('event-categories/{id}', [Admin::class, 'showCategory'])->whereNumber('id');
    Route::put('event-categories/{id}', [Admin::class, 'saveCategory'])->whereNumber('id');
    Route::delete('event-categories/{id}', [Admin::class, 'removeCategory'])->whereNumber('id');
    Route::post('events', [Admin::class, 'saveEvent']);
    Route::post('events/import', [Admin::class, 'import']);
    Route::get('events/{id}', [Admin::class, 'showEvent'])->whereNumber('id');
    Route::put('events/{id}', [Admin::class, 'saveEvent'])->whereNumber('id');
    Route::delete('events/{id}', [Admin::class, 'removeEvent'])->whereNumber('id');
    Route::put('settings', [Admin::class, 'updateSettings']);
});
