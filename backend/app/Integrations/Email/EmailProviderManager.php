<?php

namespace App\Integrations\Email;

use App\Contracts\EmailProviderInterface;
use App\Integrations\Email\Gmail\GmailProvider;
use App\Integrations\Email\OAuth\OAuthStateStore;
use App\Integrations\Email\Outlook\OutlookProvider;
use App\Integrations\Email\Sandbox\SandboxEmailProvider;
use App\Integrations\Email\Zoho\ZohoProvider;
use App\Models\ConnectedAccount;
use App\Services\Accounts\ConnectedAccountRegistrar;
use App\Support\ApiException;
use Illuminate\Contracts\Container\Container;
use InvalidArgumentException;

/** Resolves the right adapter: real provider when configured, sandbox only when explicitly enabled. */
class EmailProviderManager
{
    public const PROVIDERS = ['gmail', 'outlook', 'zoho'];

    public const LABELS = ['gmail' => 'Gmail', 'outlook' => 'Outlook', 'zoho' => 'Zoho Mail'];

    public function __construct(private readonly Container $container) {}

    /** Provider used to start a new connection; throws INTEGRATION_NOT_CONFIGURED when unavailable. */
    public function forConnect(string $key): EmailProviderInterface
    {
        $real = $this->real($key);
        if ($real->isConfigured()) {
            return $real;
        }
        if ($this->sandboxEnabled()) {
            return $this->sandbox($key);
        }

        throw ApiException::integrationNotConfigured(self::LABELS[$key] ?? 'Email');
    }

    public function forAccount(ConnectedAccount $account): EmailProviderInterface
    {
        if ($account->is_sandbox && ! $this->sandboxEnabled()) {
            throw ApiException::integrationNotConfigured('Sandbox email');
        }

        return $account->is_sandbox ? $this->sandbox($account->provider) : $this->real($account->provider);
    }

    /** For OAuth callbacks: sandbox states are flagged at creation time. */
    public function forCallback(string $key, bool $sandbox): EmailProviderInterface
    {
        return $sandbox && $this->sandboxEnabled() ? $this->sandbox($key) : $this->real($key);
    }

    public function real(string $key): AbstractOAuthEmailProvider
    {
        return match ($key) {
            'gmail' => $this->container->make(GmailProvider::class),
            'outlook' => $this->container->make(OutlookProvider::class),
            'zoho' => $this->container->make(ZohoProvider::class),
            default => throw new InvalidArgumentException('Unknown email provider.'),
        };
    }

    public function sandbox(string $key): SandboxEmailProvider
    {
        if (! in_array($key, self::PROVIDERS, true)) {
            throw new InvalidArgumentException('Unknown email provider.');
        }

        return new SandboxEmailProvider($key, $this->container->make(OAuthStateStore::class), $this->container->make(ConnectedAccountRegistrar::class));
    }

    public function sandboxEnabled(): bool
    {
        return (bool) config('integrations.sandbox') && ! app()->isProduction();
    }
}
