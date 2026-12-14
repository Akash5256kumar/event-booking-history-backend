<?php

namespace App\Integrations\Events;

use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Http\Client\RequestException;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;

/** Shared HTTP defaults for event connectors: timeouts + 2 retries on transient failures. */
final class ProviderHttp
{
    public static function client(string $baseUrl): PendingRequest
    {
        return Http::baseUrl($baseUrl)
            ->acceptJson()
            ->connectTimeout(5)
            ->timeout(20)
            ->retry(3, fn (int $attempt) => $attempt * 300, function (\Throwable $e) {
                return $e instanceof ConnectionException
                    || ($e instanceof RequestException && ($e->response->serverError() || $e->response->status() === 429));
            }, throw: false);
    }

    /** @return array<string, mixed> */
    public static function json(Response $response, string $provider): array
    {
        if ($response->failed()) {
            throw new EventProviderException("{$provider} request failed with HTTP {$response->status()}");
        }

        $json = $response->json();
        if (! is_array($json)) {
            throw new EventProviderException("{$provider} returned an unexpected response");
        }

        return $json;
    }
}
