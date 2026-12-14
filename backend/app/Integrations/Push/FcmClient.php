<?php

namespace App\Integrations\Push;

use Google\Auth\Credentials\ServiceAccountCredentials;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

/**
 * Firebase Cloud Messaging HTTP v1 client. Authenticates with a service-account JSON
 * (config('services.firebase.credentials') — a file path or the raw JSON) and caches the
 * OAuth2 access token for ~50 minutes.
 */
class FcmClient
{
    public const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';

    public const TOKEN_CACHE_KEY = 'fcm:access_token';

    public function isConfigured(): bool
    {
        return filled($this->projectId()) && $this->credentials() !== null;
    }

    public function projectId(): ?string
    {
        return config('services.firebase.project_id') ?: ($this->credentials()['project_id'] ?? null);
    }

    /** @param  array<string, mixed>  $message  FCM v1 `message` object without `token` */
    public function send(string $deviceToken, array $message): FcmResult
    {
        $url = sprintf('https://fcm.googleapis.com/v1/projects/%s/messages:send', $this->projectId());

        try {
            $response = Http::withToken($this->accessToken())
                ->acceptJson()->connectTimeout(5)->timeout(15)
                ->post($url, ['message' => ['token' => $deviceToken] + $message]);
        } catch (ConnectionException) {
            return new FcmResult(false, error: 'connection_failed', retryable: true);
        }

        if ($response->successful()) {
            return new FcmResult(true, messageId: $response->json('name'));
        }

        $errorCode = collect(Arr::wrap($response->json('error.details')))
            ->pluck('errorCode')->filter()->first() ?? $response->json('error.status') ?? 'HTTP_'.$response->status();

        if ($response->status() === 401) {
            Cache::forget(self::TOKEN_CACHE_KEY);
        }

        return new FcmResult(
            false,
            error: mb_substr((string) $errorCode, 0, 100),
            unregistered: $errorCode === 'UNREGISTERED',
            retryable: $response->status() === 429 || $response->serverError() || $response->status() === 401,
        );
    }

    protected function accessToken(): string
    {
        return Cache::remember(self::TOKEN_CACHE_KEY, now()->addMinutes(50), function () {
            $token = (new ServiceAccountCredentials(self::SCOPE, $this->credentials()))->fetchAuthToken();

            return $token['access_token'] ?? throw new \RuntimeException('FCM access token could not be obtained');
        });
    }

    /** @return array<string, mixed>|null */
    private function credentials(): ?array
    {
        $value = config('services.firebase.credentials');
        if (blank($value)) {
            return null;
        }
        $json = str_starts_with(ltrim($value), '{') ? $value : (is_readable($value) ? file_get_contents($value) : null);
        $data = $json ? json_decode($json, true) : null;

        return is_array($data) && isset($data['client_email'], $data['private_key']) ? $data : null;
    }
}
