<?php

namespace App\Integrations\Push;

final class FcmResult
{
    public function __construct(
        public readonly bool $success,
        public readonly ?string $messageId = null,
        public readonly ?string $error = null,
        /** Token is no longer valid (UNREGISTERED / 404) — the device should be removed. */
        public readonly bool $unregistered = false,
        /** Transient failure (429 / 5xx / network) — worth retrying. */
        public readonly bool $retryable = false,
    ) {}
}
