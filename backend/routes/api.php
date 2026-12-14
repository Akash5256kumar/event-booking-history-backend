<?php

use Illuminate\Support\Facades\Route;

/*
 * Versioned API. Each module owns one file in routes/api/v1/ so modules can be
 * developed independently. Files are loaded in alphabetical order.
 */
Route::prefix('v1')->as('v1.')->group(function () {
    foreach (glob(__DIR__.'/api/v1/*.php') as $file) {
        require $file;
    }
});
