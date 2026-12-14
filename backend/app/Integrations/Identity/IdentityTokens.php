<?php

namespace App\Integrations\Identity;

use App\Support\ApiException;
use Firebase\JWT\JWK;
use Firebase\JWT\JWT;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;

class IdentityTokens
{
    public function verify(string $provider, string $token, array $audiences): array
    {
        if ($audiences === []) {
            throw ApiException::integrationNotConfigured(ucfirst($provider));
        }
        $cache = 'identity_jwks:'.$provider;
        $keys = Cache::remember($cache, now()->addMinutes((int) config('integrations.jwks.cache_minutes')), function () use ($provider): array {
            $keys = Http::acceptJson()->timeout(5)->get(config('integrations.jwks.'.$provider))->throw()->json();
            if (! is_array($keys) || empty($keys['keys'])) {
                throw ApiException::upstream();
            }

            return $keys;
        });

        try {
            $claims = (array) JWT::decode($token, JWK::parseKeySet($keys, 'RS256'));
        } catch (\UnexpectedValueException|\DomainException|\InvalidArgumentException) {
            throw $this->invalid();
        }
        $issuers = $provider === 'apple' ? ['https://appleid.apple.com'] : ['https://accounts.google.com', 'accounts.google.com'];
        if (! in_array($claims['iss'] ?? null, $issuers, true)
            || ! is_string($claims['aud'] ?? null) || ! in_array($claims['aud'], $audiences, true)
            || ! is_numeric($claims['exp'] ?? null) || ! is_string($claims['sub'] ?? null) || $claims['sub'] === '') {
            throw $this->invalid();
        }

        return $claims;
    }

    private function invalid(): ApiException
    {
        return new ApiException('INVALID_CREDENTIALS', 'The identity token could not be verified.', 401);
    }
}
