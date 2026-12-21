<?php

namespace App\Http\Controllers;

use App\Http\Resources\UserResource;
use App\Models\User;
use App\Models\VerificationCode;
use App\Services\Auth\VerificationCodes;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;

class AuthController extends Controller
{
    public function register(Request $request, VerificationCodes $codes): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate([
            'name' => 'required|string|max:120',
            'email' => 'required|email|max:254|unique:users,email',
            'password' => 'required|string|min:8|max:72|confirmed',
            'device_name' => 'required|string|max:120',
        ]);

        try {
            $user = User::query()->create(collect($data)->only(['name', 'email', 'password'])->all());
        } catch (UniqueConstraintViolationException) {
            throw ValidationException::withMessages(['email' => ['The email has already been taken.']]);
        }

        $codes->send($user, VerificationCode::PURPOSE_EMAIL_VERIFICATION);

        return ApiResponse::created($this->session($user, $data['device_name']));
    }

    public function login(Request $request): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate(['email' => 'required|email|max:254', 'password' => 'required|string|max:72', 'device_name' => 'required|string|max:120']);
        $user = User::query()->where('email', $data['email'])->first();

        $passwordHash = $user?->password ?? '$2y$12$CwTycUXWue0Thq9StjUM0uJ8nN78z4XtrZPTYrL/3wXtN6.1VS8ve';
        if (! password_verify($data['password'], $passwordHash) || $user?->password === null) {
            throw new ApiException('INVALID_CREDENTIALS', 'Invalid email or password.', 401);
        }

        return ApiResponse::success($this->session($user, $data['device_name']));
    }

    public function me(Request $request): JsonResponse
    {
        return ApiResponse::success(new UserResource($request->user()->load('profile')));
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()->delete();

        return ApiResponse::success();
    }

    public function logoutAll(Request $request): JsonResponse
    {
        $request->user()->tokens()->delete();

        return ApiResponse::success();
    }

    public function sendCode(Request $request, VerificationCodes $codes): JsonResponse
    {
        if ($request->user()->email_verified_at === null) {
            $codes->send($request->user(), VerificationCode::PURPOSE_EMAIL_VERIFICATION);
        }

        return ApiResponse::success();
    }

    public function verify(Request $request, VerificationCodes $codes): JsonResponse
    {
        $data = $request->validate(['code' => 'required|string|regex:/^[0-9]{6}$/D']);
        $user = $request->user();
        if ($user->email_verified_at === null) {
            $codes->consume($user, VerificationCode::PURPOSE_EMAIL_VERIFICATION, $data['code'],
                fn (User $locked) => $locked->forceFill(['email_verified_at' => now()])->save());
        }

        return ApiResponse::success(new UserResource($user->refresh()->load('profile')));
    }

    public function forgot(Request $request, VerificationCodes $codes): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate(['email' => 'required|email|max:254']);
        $user = User::query()->where('email', $data['email'])->first();
        if ($user !== null) {
            $codes->send($user, VerificationCode::PURPOSE_PASSWORD_RESET);
        }

        return ApiResponse::success();
    }

    public function reset(Request $request, VerificationCodes $codes): JsonResponse
    {
        $this->normalizeEmail($request);
        $data = $request->validate([
            'email' => 'required|email|max:254',
            'code' => 'required|string|regex:/^[0-9]{6}$/D',
            'password' => 'required|string|min:8|max:72|confirmed',
        ]);
        $user = User::query()->where('email', $data['email'])->first();
        if ($user === null) {
            throw new ApiException('CODE_EXPIRED', 'Request a new verification code.', 410);
        }
        $codes->consume($user, VerificationCode::PURPOSE_PASSWORD_RESET, $data['code'], function (User $locked) use ($data) {
            $locked->update(['password' => $data['password']]);
            if ($locked->email_verified_at === null) {
                $locked->forceFill(['email_verified_at' => now()])->save();
            }
            $locked->tokens()->delete();
        });

        return ApiResponse::success();
    }

    private function normalizeEmail(Request $request): void
    {
        if (is_string($request->input('email'))) {
            $request->merge(['email' => strtolower($request->input('email'))]);
        }
    }

    public function session(User $user, string $device): array
    {
        $user->forceFill(['last_login_at' => now()])->save();

        return [
            'token' => $user->createToken($device, ['*'], now()->addDays(30))->plainTextToken,
            'user' => (new UserResource($user->load('profile')))->resolve(),
        ];
    }
}
