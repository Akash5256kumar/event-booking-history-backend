<?php

use Illuminate\Support\Facades\Route;

Route::withoutMiddleware('web')->group(function (): void {
    Route::view('/', 'welcome')->name('home');
    Route::view('/privacy-policy', 'privacy-policy')->name('privacy-policy');
    Route::view('/terms-and-conditions', 'terms-and-conditions')->name('terms-and-conditions');
    Route::view('/delete-account', 'delete-account')->name('delete-account');
});
