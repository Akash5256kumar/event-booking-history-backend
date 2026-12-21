<?php

namespace App\Http\Controllers;

use App\Integrations\Identity\IdentityTokens;
use App\Models\User;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Illuminate\Database\UniqueConstraintViolationException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SocialAuthController extends Controller
{
    public function signIn(Request $request, string $provider, IdentityTokens $tokens, AuthController $auth): JsonResponse
    {
        $tokenField = $provider === 'google' ? 'id_token' : 'identity_token';
        $data = $request->validate([
            $tokenField => 'required|string|max:4096',
            'device_name' => 'required|string|max:120',
            'name' => 'nullable|string|max:120',
        ]);
        $audiences = $provider === 'google' ? config('services.google.sign_in_client_ids') : array_filter([config('services.apple.client_id')]);
        $claims = $tokens->verify($provider, $data[$tokenField], $audiences);
        $column = $provider.'_id';

        try {
            [$user, $new] = DB::transaction(function () use ($claims, $data, $column): array {
                $user = User::query()->where($column, $claims['sub'])->first();
                if ($user !== null) {
                    return [$user, false];
                }
                $email = strtolower(is_string($claims['email'] ?? null) ? $claims['email'] : '');
                if (! in_array($claims['email_verified'] ?? null, [true, 'true'], true) || ! filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 254) {
                    throw new ApiException('INVALID_CREDENTIALS', 'The provider did not supply a verified email address.', 401);
                }
                $existing = User::query()->where('email', $email)->lockForUpdate()->first();
                if ($existing !== null) {
                    return [$this->linkIdentity($existing, $column, $claims['sub']), false];
                }
                $name = $data['name'] ?? (is_string($claims['name'] ?? null) ? $claims['name'] : strstr($email, '@', true));
                $user = User::query()->create(['name' => mb_substr($name, 0, 120), 'email' => $email, $column => $claims['sub']]);
                $user->forceFill(['email_verified_at' => now()])->save();

                return [$user, true];
            });
        } catch (UniqueConstraintViolationException) {
            throw new ApiException('CONFLICT', 'This identity or email is already registered. Try signing in again.', 409);
        }

        return ApiResponse::success([...$auth->session($user, $data['device_name']), 'is_new_user' => $new]);
    }

    /**
     * Links a provider identity to an account that already uses the provider's verified email.
     *
     * The provider has proven ownership of the email. If the account never verified that email,
     * whoever registered it may not own the address, so its password and sessions are revoked.
     */
    private function linkIdentity(User $user, string $column, string $subject): User
    {
        if ($user->{$column} !== null && $user->{$column} !== $subject) {
            throw new ApiException('CONFLICT', 'This email is linked to a different account with this provider.', 409);
        }

        if ($user->email_verified_at === null) {
            $user->tokens()->delete();
            $user->forceFill(['password' => null, 'remember_token' => null, 'email_verified_at' => now()]);
        }

        $user->forceFill([$column => $subject])->save();

        return $user;
    }
}
