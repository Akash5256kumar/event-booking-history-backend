<?php

use App\Http\Controllers\ConnectedAccountsController as Accounts;
use Illuminate\Support\Facades\Route;

Route::get('oauth/google/callback', [Accounts::class, 'callback'])->middleware('throttle:webhooks')->name('v1.oauth.google.callback');
Route::get('oauth/microsoft/callback', [Accounts::class, 'callback'])->middleware('throttle:webhooks')->name('v1.oauth.microsoft.callback');
Route::get('oauth/zoho/callback', [Accounts::class, 'callback'])->middleware('throttle:webhooks')->name('v1.oauth.zoho.callback');

Route::prefix('connected-accounts')->middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
    Route::get('/', [Accounts::class, 'index']);
    Route::post('gmail/connect-code', [Accounts::class, 'connectGmailWithCode'])->middleware('throttle:sync');
    Route::post('{provider}/connect', [Accounts::class, 'connect'])->whereIn('provider', ['gmail', 'outlook', 'zoho'])->middleware('throttle:sync');
    Route::whereNumber('id')->group(function (): void {
        Route::get('{id}', [Accounts::class, 'show']);
        Route::post('{id}/sync', [Accounts::class, 'sync'])->middleware('throttle:sync');
        Route::post('{id}/sync-history', [Accounts::class, 'syncHistory'])->middleware('throttle:sync');
        Route::post('{id}/pause', [Accounts::class, 'pause']);
        Route::post('{id}/resume', [Accounts::class, 'resume']);
        Route::post('{id}/reconnect', [Accounts::class, 'reconnect'])->middleware('throttle:sync');
        Route::delete('{id}', [Accounts::class, 'disconnect']);
    });
});
