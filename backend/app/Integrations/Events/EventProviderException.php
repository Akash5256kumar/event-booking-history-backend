<?php

namespace App\Integrations\Events;

use RuntimeException;

/** Raised when an event provider call fails. Message is safe to store (no secrets). */
class EventProviderException extends RuntimeException {}
