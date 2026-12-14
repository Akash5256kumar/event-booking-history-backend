<?php

namespace App\Services\Events;

final class EventSyncResult
{
    public int $fetched = 0;

    public int $created = 0;

    public int $updated = 0;

    public int $linked = 0;

    public int $skipped = 0;

    public int $statusChanges = 0;

    public int $expired = 0;

    /** @var list<string> */
    public array $errors = [];

    public function __construct(public readonly string $provider, public string $status = 'success') {}

    public function summary(): string
    {
        if ($this->status === 'skipped') {
            return 'Credentials not configured — provider skipped (pending authorization).';
        }
        $s = "fetched {$this->fetched}, created {$this->created}, updated {$this->updated}, linked {$this->linked}, status changes {$this->statusChanges}";

        return $this->errors ? $s.'; errors: '.implode('; ', array_slice($this->errors, 0, 5)) : $s;
    }

    public function toArray(): array
    {
        return get_object_vars($this);
    }
}
