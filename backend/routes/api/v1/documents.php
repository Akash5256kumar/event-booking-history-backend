<?php

use App\Http\Controllers\DocumentsController as Documents;
use Illuminate\Support\Facades\Route;

Route::prefix('documents')->middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
    Route::get('/', [Documents::class, 'index']);
    Route::post('upload', [Documents::class, 'upload'])->middleware('throttle:uploads');
    Route::get('{id}', [Documents::class, 'show'])->whereNumber('id');
    Route::delete('{id}', [Documents::class, 'destroy'])->whereNumber('id');
});
