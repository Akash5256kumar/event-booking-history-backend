<?php

namespace App\Services\Extraction\Exceptions;

use RuntimeException;
use Throwable;

/**
 * Permanent extraction failure (refusal, truncated output, malformed JSON, bad request).
 * Never becomes a booking; recorded as extracted_data.status = failed.
 */
class ExtractionFailedException extends RuntimeException
{
    public function __construct(
        public readonly string $reason,
        public readonly ?string $model = null,
        public readonly ?int $inputTokens = null,
        public readonly ?int $outputTokens = null,
        ?Throwable $previous = null,
    ) {
        parent::__construct("Extraction failed: {$reason}", 0, $previous);
    }
}
