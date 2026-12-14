<?php

namespace App\Support;

use RuntimeException;

/**
 * Domain error with a contract error code (docs/CONTRACTS.md §1.2).
 * The message must be safe to show to end users.
 */
class ApiException extends RuntimeException
{
    public function __construct(
        public readonly string $errorCode,
        string $message,
        public readonly int $status = 422,
        public readonly array $details = [],
    ) {
        parent::__construct($message);
    }

    public static function notFound(string $message = 'Resource not found.'): self
    {
        return new self('NOT_FOUND', $message, 404);
    }

    public static function integrationNotConfigured(string $provider): self
    {
        return new self('INTEGRATION_NOT_CONFIGURED', "The {$provider} integration is not configured on this server yet.", 422);
    }

    public static function upstream(string $message = 'The external provider is temporarily unavailable. Please try again.'): self
    {
        return new self('UPSTREAM_ERROR', $message, 502);
    }
}
