<?php

namespace App\Data;

use Carbon\CarbonImmutable;

final readonly class EmailHistoryRange
{
    public function __construct(
        public CarbonImmutable $start,
        public CarbonImmutable $endExclusive,
    ) {}

    public function contains(?CarbonImmutable $receivedAt): bool
    {
        return $receivedAt !== null && $receivedAt->gte($this->start) && $receivedAt->lt($this->endExclusive);
    }
}
