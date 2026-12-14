<?php

namespace App\Http\Controllers;

use App\Integrations\Identity\IdentityTokens;
use App\Jobs\Accounts\RenewAccountSubscription;
use App\Jobs\Sync\SyncConnectedAccount;
use App\Models\ConnectedAccount;
use App\Models\IntegrationSubscription;
use App\Models\WebhookReceipt;
use App\Support\ApiException;
use Illuminate\Http\Request;
use Illuminate\Http\Response;

class WebhooksController extends Controller
{
    public function gmail(Request $request, IdentityTokens $tokens): Response
    {
        $audience = config('services.google.pubsub_audience');
        $serviceAccount = config('services.google.pubsub_service_account');
        if (! $audience || ! $serviceAccount) {
            throw new ApiException('INTEGRATION_NOT_CONFIGURED', 'Gmail push authentication is unavailable.', 503);
        }
        $claims = $tokens->verify('google', $request->bearerToken() ?? '', [$audience]);
        if (($claims['email_verified'] ?? null) !== true || ($claims['email'] ?? null) !== $serviceAccount) {
            throw new ApiException('FORBIDDEN', 'Unrecognized push identity.', 403);
        }
        $data = $request->validate(['message.messageId' => 'required|string|max:191', 'message.data' => 'required|string|max:2048']);
        $message = json_decode(base64_decode($data['message']['data'], true) ?: '', true);
        if (! is_array($message) || ! is_string($message['emailAddress'] ?? null)) {
            throw new ApiException('VALIDATION_ERROR', 'Missing Gmail mailbox address.');
        }
        $key = $data['message']['messageId'];
        if (WebhookReceipt::claim('gmail', $key)) {
            try {
                ConnectedAccount::query()->syncable()->where('provider', 'gmail')->where('is_sandbox', false)
                    ->where('email', strtolower($message['emailAddress']))->eachById(fn (ConnectedAccount $account) => SyncConnectedAccount::dispatch($account->id, 'webhook'));
            } catch (\Throwable $error) {
                WebhookReceipt::query()->where('provider', 'gmail')->where('receipt_key', $key)->delete();
                throw $error;
            }
        }

        return response()->noContent();
    }

    public function outlook(Request $request): Response
    {
        $validation = $request->query('validationToken');
        if (is_string($validation) && strlen($validation) <= 4096) {
            return response($validation)->header('Content-Type', 'text/plain; charset=UTF-8')->header('X-Content-Type-Options', 'nosniff');
        }

        $data = $request->validate(['value' => 'required|array|max:500', 'value.*' => 'array']);
        foreach ($data['value'] as $item) {
            if (! is_string($item['subscriptionId'] ?? null) || ! is_string($item['clientState'] ?? null)) {
                continue;
            }
            $subscription = IntegrationSubscription::query()->with('connectedAccount')->where('provider', 'outlook')
                ->where('provider_subscription_id', $item['subscriptionId'])->first();
            if ($subscription === null || ! is_string($subscription->client_state) || ! hash_equals($subscription->client_state, $item['clientState'])) {
                continue;
            }
            $account = $subscription->connectedAccount;
            if (! $account?->canSync()) {
                continue;
            }
            $lifecycle = $item['lifecycleEvent'] ?? null;
            if ($lifecycle === 'subscriptionRemoved') {
                $subscription->update(['status' => 'removed']);
            }
            if (in_array($lifecycle, ['reauthorizationRequired', 'subscriptionRemoved'], true)) {
                RenewAccountSubscription::dispatch($account->id);
            }
            SyncConnectedAccount::dispatch($account->id, 'webhook');
            $subscription->update(['last_notification_at' => now()]);
        }

        return response()->noContent(202);
    }
}
