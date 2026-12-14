<?php

use App\Http\Controllers\AuthController;
use App\Http\Controllers\ProfileController;
use App\Http\Controllers\SocialAuthController;
use Illuminate\Support\Facades\Route;

Route::prefix('auth')->middleware('throttle:auth')->group(function (): void {
    Route::post('register', [AuthController::class, 'register']);
    Route::post('social/{provider}', [SocialAuthController::class, 'signIn'])->whereIn('provider', ['google', 'apple']);
    Route::post('login', [AuthController::class, 'login']);
    Route::post('forgot-password', [AuthController::class, 'forgot'])->middleware('throttle:otp');
    Route::post('reset-password', [AuthController::class, 'reset']);
});

Route::middleware(['auth:sanctum', 'throttle:api'])->group(function (): void {
    Route::get('auth/me', [AuthController::class, 'me']);
    Route::post('auth/logout', [AuthController::class, 'logout']);
    Route::post('auth/logout-all', [AuthController::class, 'logoutAll']);
    Route::post('auth/email/send-code', [AuthController::class, 'sendCode'])->middleware('throttle:otp');
    Route::post('auth/email/verify', [AuthController::class, 'verify'])->middleware('throttle:otp');
    Route::get('profile', [AuthController::class, 'me']);
    Route::put('profile', [ProfileController::class, 'update']);
    Route::delete('profile', [ProfileController::class, 'delete']);
    Route::get('profile/export', [ProfileController::class, 'export']);
    Route::get('preferences', [ProfileController::class, 'preferences']);
    Route::put('preferences', [ProfileController::class, 'updatePreferences']);
    Route::post('devices', [ProfileController::class, 'registerDevice']);
    Route::delete('devices', [ProfileController::class, 'deleteDevice']);
});
