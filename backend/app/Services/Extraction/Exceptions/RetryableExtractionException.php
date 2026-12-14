<?php

namespace App\Services\Extraction\Exceptions;

use RuntimeException;

/** Transient provider failure (rate limit, overload, timeout, 5xx). The job retries with backoff. */
class RetryableExtractionException extends RuntimeException {}
