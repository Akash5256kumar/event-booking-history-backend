<?php

namespace App\Http\Controllers;

use App\Data\EmailHistoryRange;
use App\Enums\AccountStatus;
use App\Http\Resources\ConnectedAccountResource;
use App\Http\Resources\SyncLogResource;
use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Email\Exceptions\OAuthCallbackException;
use App\Integrations\Email\Gmail\GmailProvider;
use App\Integrations\Email\OAuth\OAuthStateStore;
use App\Integrations\Email\Zoho\ZohoProvider;
use App\Jobs\Sync\SyncConnectedAccount;
use App\Models\ConnectedAccount;
use App\Services\Accounts\AccountDisconnectService;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;

class ConnectedAccountsController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        return ApiResponse::success(ConnectedAccountResource::collection($request->user()->connectedAccounts()->whereIn('provider', EmailProviderManager::PROVIDERS)->with('latestHistorySync')->latest('id')->get()));
    }

    public function connect(Request $request, string $provider, EmailProviderManager $providers): JsonResponse
    {
        return ApiResponse::success($providers->forConnect($provider)->authorize($request->user()));
    }

    /**
     * Connect Gmail with a server auth code from Google Sign-In on the device, then import the
     * last 30 days of booking emails so bookings appear without a separate setup step.
     */
    public function connectGmailWithCode(Request $request, GmailProvider $gmail): JsonResponse
    {
        $data = $request->validate(['server_auth_code' => 'required|string|max:2048']);
        if (! $gmail->isConfigured()) {
            throw ApiException::integrationNotConfigured('Gmail');
        }

        try {
            $account = $gmail->connectWithServerAuthCode($request->user(), $data['server_auth_code']);
        } catch (OAuthCallbackException $error) {
            $status = $error->reason === 'conflict' ? 409 : 422;
            throw new ApiException('GMAIL_CONNECT_FAILED', $error->getMessage(), $status);
        }

        $today = CarbonImmutable::today($request->user()->timezone());
        SyncConnectedAccount::dispatch($account->id, 'history', new EmailHistoryRange($today->subDays(29)->utc(), $today->addDay()->utc()));

        return ApiResponse::success(new ConnectedAccountResource($account->load('latestHistorySync')), 'Gmail connected', 201);
    }

    public function callback(Request $request, OAuthStateStore $states, EmailProviderManager $providers): RedirectResponse
    {
        $provider = match (true) {
            $request->routeIs('v1.oauth.google.callback') => 'gmail',
            $request->routeIs('v1.oauth.zoho.callback') => 'zoho',
            default => 'outlook',
        };
        $state = $request->query('state');
        $code = $request->query('code');
        $params = ['status' => 'error', 'provider' => $provider, 'error' => 'invalid_state'];
        $authorization = is_string($state) ? $states->peek($state) : null;
        if (($authorization['provider'] ?? null) === $provider) {
            try {
                if (! is_string($code) || $code === '') {
                    $states->pull($state);
                    $params['error'] = 'authorization_denied';
                } else {
                    $adapter = $providers->forCallback($provider, $authorization['sandbox']);
                    if ($adapter instanceof ZohoProvider) {
                        // Multi-DC: Zoho names the person's data centre on the redirect.
                        $adapter->useAccountsServer($request->query('accounts-server'));
                    }
                    $account = $adapter->handleCallback($code, $state);
                    $params = ['status' => 'success', 'provider' => $provider, 'account_id' => $account->id];
                }
            } catch (OAuthCallbackException $error) {
                $params['error'] = $error->reason;
            } catch (\Throwable $error) {
                report($error);
                $params['error'] = 'connection_failed';
            }
        }

        return redirect()->away(config('booking.mobile_scheme').'://oauth-complete?'.http_build_query($params))
            ->header('Cache-Control', 'no-store')->header('Referrer-Policy', 'no-referrer');
    }

    public function show(Request $request, int $id): JsonResponse
    {
        $account = $this->owned($request, $id);

        return ApiResponse::success([
            ...(new ConnectedAccountResource($account))->resolve(),
            'recent_syncs' => SyncLogResource::collection($account->syncLogs()->latest('id')->limit(10)->get())->resolve(),
        ]);
    }

    public function sync(Request $request, int $id): JsonResponse
    {
        $account = $this->owned($request, $id);
        if (! $account->canSync() || $account->cursor_established_at === null) {
            throw new ApiException('CONFLICT', 'Resume or reconnect this account before syncing.', 409);
        }
        SyncConnectedAccount::dispatch($account->id);

        return ApiResponse::success(['queued' => true], 'Sync requested', 202);
    }

    public function syncHistory(Request $request, int $id): JsonResponse
    {
        $account = $this->owned($request, $id);
        if (! $account->canSync() || $account->cursor_established_at === null) {
            throw new ApiException('CONFLICT', 'Resume or reconnect this account before importing history.', 409);
        }

        $timezone = $request->user()->timezone();
        $today = CarbonImmutable::today($timezone);
        $data = $request->validate([
            'period' => ['required', 'in:last_7_days,last_30_days,custom'],
            'start_date' => ['required_if:period,custom', 'prohibited_if:period,last_7_days,last_30_days', 'date_format:Y-m-d', 'before_or_equal:'.$today->toDateString()],
            'end_date' => ['required_if:period,custom', 'prohibited_if:period,last_7_days,last_30_days', 'date_format:Y-m-d', 'after_or_equal:start_date', 'before_or_equal:'.$today->toDateString()],
        ]);

        $range = match ($data['period']) {
            'last_7_days' => new EmailHistoryRange($today->subDays(6)->utc(), $today->addDay()->utc()),
            'last_30_days' => new EmailHistoryRange($today->subDays(29)->utc(), $today->addDay()->utc()),
            'custom' => new EmailHistoryRange(
                CarbonImmutable::parse($data['start_date'], $timezone)->utc(),
                CarbonImmutable::parse($data['end_date'], $timezone)->addDay()->utc(),
            ),
        };

        SyncConnectedAccount::dispatch($account->id, 'history', $range);

        return ApiResponse::success(['queued' => true], 'History import requested', 202);
    }

    public function pause(Request $request, int $id): JsonResponse
    {
        return $this->setPaused($request, $id, true);
    }

    public function resume(Request $request, int $id): JsonResponse
    {
        return $this->setPaused($request, $id, false);
    }

    public function reconnect(Request $request, int $id, EmailProviderManager $providers): JsonResponse
    {
        $account = $this->owned($request, $id);

        return ApiResponse::success($providers->forAccount($account)->authorize($request->user(), $account));
    }

    public function disconnect(Request $request, int $id, AccountDisconnectService $service): JsonResponse
    {
        $account = $this->owned($request, $id);
        $data = $request->validate(['delete_data' => 'sometimes|boolean']);
        $service->disconnect($account, (bool) ($data['delete_data'] ?? false));

        return ApiResponse::success();
    }

    private function owned(Request $request, int $id): ConnectedAccount
    {
        return $request->user()->connectedAccounts()->whereIn('provider', EmailProviderManager::PROVIDERS)->findOrFail($id);
    }

    private function setPaused(Request $request, int $id, bool $paused): JsonResponse
    {
        $account = $this->owned($request, $id);
        if (in_array($account->status, [AccountStatus::Disconnected, AccountStatus::ReauthRequired], true)) {
            throw new ApiException('CONFLICT', 'Reconnect this account first.', 409);
        }
        $account->update(['status' => $paused ? AccountStatus::Paused : AccountStatus::Active, 'sync_enabled' => ! $paused]);

        return ApiResponse::success(new ConnectedAccountResource($account));
    }
}
