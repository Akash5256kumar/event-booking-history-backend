<?php

use App\Http\Controllers\WebhooksController;
use Illuminate\Support\Facades\Route;

Route::prefix('webhooks')->middleware('throttle:webhooks')->group(function (): void {
    Route::post('gmail', [WebhooksController::class, 'gmail']);
    Route::post('outlook', [WebhooksController::class, 'outlook']);
    Route::post('outlook/lifecycle', [WebhooksController::class, 'outlook']);
});
