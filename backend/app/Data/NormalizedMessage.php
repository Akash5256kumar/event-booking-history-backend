<?php

namespace App\Data;

use Carbon\CarbonImmutable;

/** Provider-neutral email (spec §12). Content is untrusted user data. */
final class NormalizedMessage
{
    /**
     * @param  list<array{id: string, filename: string, mime_type: string, size: int, data?: string}>  $attachments  metadata (plus the bytes of small inline parts)
     */
    public function __construct(
        public readonly string $provider,
        public readonly string $externalId,
        public readonly ?string $threadId,
        public readonly ?string $internetMessageId,
        public readonly ?string $subject,
        public readonly ?string $senderEmail,
        public readonly ?string $senderName,
        public readonly ?CarbonImmutable $receivedAt,
        public readonly string $textBody,
        public readonly ?string $htmlBody = null,
        public readonly array $attachments = [],
        public readonly array $labels = [],
    ) {}
}
