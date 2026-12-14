<?php

namespace App\Http\Controllers;

use App\Enums\AccountStatus;
use App\Http\Resources\ConnectedAccountResource;
use App\Http\Resources\SyncLogResource;
use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Email\Exceptions\OAuthCallbackException;
use App\Integrations\Email\OAuth\OAuthStateStore;
use App\Jobs\Sync\SyncConnectedAccount;
use App\Models\ConnectedAccount;
use App\Services\Accounts\AccountDisconnectService;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;

class ConnectedAccountsController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        return ApiResponse::success(ConnectedAccountResource::collection($request->user()->connectedAccounts()->whereIn('provider', EmailProviderManager::PROVIDERS)->latest('id')->get()));
    }

    public function connect(Request $request, string $provider, EmailProviderManager $providers): JsonResponse
    {
        return ApiResponse::success($providers->forConnect($provider)->authorize($request->user()));
    }

    public function callback(Request $request, OAuthStateStore $states, EmailProviderManager $providers): RedirectResponse
    {
        $provider = $request->routeIs('v1.oauth.google.callback') ? 'gmail' : 'outlook';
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
                    $account = $providers->forCallback($provider, $authorization['sandbox'])->handleCallback($code, $state);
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
