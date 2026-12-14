<?php

namespace App\Integrations\Email\Exceptions;

use RuntimeException;

/**
 * Transient or unexpected provider failure. Messages are sanitised: they carry
 * HTTP status and provider error codes only, never tokens or message content.
 */
class ProviderException extends RuntimeException
{
    public function __construct(string $message, public readonly ?int $httpStatus = null, public readonly ?string $providerCode = null)
    {
        parent::__construct($message);
    }
}
