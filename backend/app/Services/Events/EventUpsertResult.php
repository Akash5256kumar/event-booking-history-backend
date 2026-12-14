<?php

namespace App\Services\Events;

use App\Models\Event;
use Carbon\CarbonInterface;

final class EventUpsertResult
{
    public const CREATED = 'created';

    public const UPDATED = 'updated';

    public const LINKED = 'linked';

    public const SKIPPED = 'skipped';

    public function __construct(
        public readonly string $action,
        public readonly ?Event $event = null,
        public readonly bool $significantChange = false,
        public readonly ?string $previousStatus = null,
        public readonly ?CarbonInterface $previousStart = null,
    ) {}
}
