<?php

namespace App\Http\Controllers;

use App\Integrations\Email\OAuth\OAuthStateStore;
use App\Integrations\Identity\IdentityTokens;
use App\Jobs\SyncGoogleCalendar;
use App\Models\IntegrationProvider;
use App\Models\User;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;

class GoogleCalendarController extends Controller
{
    public function connect(Request $request, OAuthStateStore $states): JsonResponse
    {
        $clientId = config('services.google.client_id');
        if (! $clientId || ! config('services.google.client_secret')) {
            throw ApiException::integrationNotConfigured('Google Calendar');
        }
        $state = $states->create($request->user()->id, 'google_calendar');

        return ApiResponse::success([
            'authorization_url' => config('integrations.gmail.authorize_url').'?'.http_build_query([
                'client_id' => $clientId, 'redirect_uri' => $this->redirectUri(), 'response_type' => 'code',
                'scope' => 'openid email https://www.googleapis.com/auth/calendar.events.readonly',
                'state' => $state['state'], 'code_challenge' => OAuthStateStore::codeChallenge($state['code_verifier']),
                'code_challenge_method' => 'S256', 'access_type' => 'offline', 'prompt' => 'consent',
            ]),
            'state' => $state['state'], 'expires_at' => $state['expires_at']->toIso8601String(),
        ]);
    }

    public function callback(Request $request, OAuthStateStore $states, IdentityTokens $identity): RedirectResponse
    {
        $state = $request->query('state');
        $authorization = is_string($state) && ($states->peek($state)['provider'] ?? null) === 'google_calendar' ? $states->pull($state) : null;
        $code = $request->query('code');
        $success = false;
        if ($authorization !== null && is_string($code) && $code !== '') {
            try {
                $clientId = config('services.google.client_id');
                $tokens = Http::asForm()->timeout(15)->post(config('integrations.gmail.token_url'), [
                    'client_id' => $clientId, 'client_secret' => config('services.google.client_secret'),
                    'code' => $code, 'redirect_uri' => $this->redirectUri(), 'grant_type' => 'authorization_code',
                    'code_verifier' => $authorization['code_verifier'],
                ]);
                $accessToken = $tokens->json('access_token');
                $idToken = $tokens->json('id_token');
                if (! $tokens->successful() || ! is_string($accessToken) || ! is_string($idToken)) {
                    throw ApiException::upstream('Google Calendar authorization could not be completed.');
                }
                $claims = $identity->verify('google', $idToken, [$clientId]);
                if (! in_array($claims['email_verified'] ?? null, [true, 'true'], true) || ! is_string($claims['email'] ?? null)) {
                    throw new ApiException('INVALID_CREDENTIALS', 'Google did not supply a verified email.', 401);
                }
                $calendar = DB::transaction(function () use ($authorization, $claims, $accessToken, $tokens) {
                    $user = User::query()->lockForUpdate()->findOrFail($authorization['user_id']);
                    $provider = IntegrationProvider::query()->firstOrCreate(['key' => 'google_calendar'], ['name' => 'Google Calendar', 'type' => 'calendar']);
                    $account = $user->connectedAccounts()->updateOrCreate(['provider' => 'google_calendar', 'external_account_id' => $claims['sub']], [
                        'integration_provider_id' => $provider->id, 'email' => strtolower($claims['email']),
                        'connected_at' => now(), 'status' => 'active', 'sync_enabled' => true,
                    ]);
                    $credential = $account->credential()->firstOrNew();
                    $credential->fill([
                        'access_token' => $accessToken, 'refresh_token' => $tokens->json('refresh_token') ?? $credential->refresh_token,
                        'expires_at' => now()->addSeconds((int) $tokens->json('expires_in', 3600)),
                    ])->save();

                    return $user->calendars()->updateOrCreate(['connected_account_id' => $account->id, 'external_calendar_id' => 'primary'], [
                        'provider' => 'google_calendar', 'name' => 'Primary calendar', 'is_primary' => true, 'sync_enabled' => true,
                    ]);
                });
                SyncGoogleCalendar::dispatch($calendar->id);
                $success = true;
            } catch (\Throwable $error) {
                report($error);
            }
        }

        return redirect()->away(config('booking.mobile_scheme').'://oauth-complete?provider=google_calendar&status='.($success ? 'success' : 'error'))
            ->header('Cache-Control', 'no-store')->header('Referrer-Policy', 'no-referrer');
    }

    public function sync(Request $request, int $id): JsonResponse
    {
        $calendar = $request->user()->calendars()->with('connectedAccount')->findOrFail($id);
        if (! $calendar->sync_enabled || ! $calendar->connectedAccount?->canSync()) {
            throw new ApiException('CONFLICT', 'Reconnect the calendar before syncing.', 409);
        }
        SyncGoogleCalendar::dispatch($calendar->id);

        return ApiResponse::success(['queued' => true], 'Sync requested', 202);
    }

    public function disconnect(Request $request, int $id): JsonResponse
    {
        $calendar = $request->user()->calendars()->with('connectedAccount.credential')->findOrFail($id);
        $account = $calendar->connectedAccount;
        $token = $account->credential?->refresh_token ?? $account->credential?->access_token;
        if ($token !== null) {
            rescue(fn () => Http::asForm()->timeout(5)->post(config('integrations.gmail.revoke_url'), ['token' => $token]), report: false);
        }
        $account->delete();

        return ApiResponse::success();
    }

    private function redirectUri(): string
    {
        return config('services.google.calendar_redirect') ?: route('v1.oauth.google-calendar.callback');
    }
}
