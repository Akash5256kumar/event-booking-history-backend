<?php

namespace App\Integrations\Email\Exceptions;

use RuntimeException;

/** OAuth callback failure; $reason is a short machine code sent to the mobile deep link. */
class OAuthCallbackException extends RuntimeException
{
    public function __construct(public readonly string $reason, string $message = 'OAuth callback failed.')
    {
        parent::__construct($message);
    }
}
