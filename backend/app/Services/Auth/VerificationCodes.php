<?php

namespace App\Services\Auth;

use App\Models\User;
use App\Models\VerificationCode;
use App\Support\ApiException;
use Closure;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;

class VerificationCodes
{
    public function send(User $user, string $purpose): void
    {
        $code = (string) random_int(100000, 999999);
        $record = DB::transaction(function () use ($user, $purpose, $code) {
            User::query()->lockForUpdate()->findOrFail($user->id);
            VerificationCode::query()->where('email', $user->email)->where('purpose', $purpose)
                ->whereNull('consumed_at')->update(['consumed_at' => now()]);

            return VerificationCode::query()->create([
                'email' => $user->email,
                'purpose' => $purpose,
                'code_hash' => Hash::make($code),
                'expires_at' => now()->addMinutes(10),
            ]);
        });

        try {
            Mail::raw("Your code is {$code}. It expires in 10 minutes.", fn ($message) => $message->to($user->email)
                ->subject($purpose === VerificationCode::PURPOSE_PASSWORD_RESET ? 'Reset your password' : 'Verify your email'));
        } catch (\Throwable $error) {
            $record->update(['consumed_at' => now()]);
            report($error);
        }
    }

    public function consume(User $user, string $purpose, string $code, Closure $apply): void
    {
        $error = DB::transaction(function () use ($user, $purpose, $code, $apply) {
            $locked = User::query()->lockForUpdate()->findOrFail($user->id);
            $record = VerificationCode::query()->where('email', $locked->email)->where('purpose', $purpose)
                ->whereNull('consumed_at')->latest('id')->first();

            if ($record === null || $record->expires_at->isPast() || $record->attempts >= 5) {
                return new ApiException('CODE_EXPIRED', 'Request a new verification code.', 410);
            }

            if (! Hash::check($code, $record->code_hash)) {
                $record->increment('attempts');

                return new ApiException('INVALID_CODE', 'The verification code is incorrect.');
            }

            $record->update(['consumed_at' => now()]);
            $apply($locked);

            return null;
        });

        if ($error !== null) {
            throw $error;
        }
    }
}
