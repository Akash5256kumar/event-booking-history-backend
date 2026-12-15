<?php

namespace App\Contracts;

/**
 * Spec §16.2. Implementations: TicketmasterConnector, PredictHQConnector, AllEventsConnector, ManualEventProvider.
 * Connectors return only real provider data — never synthetic events.
 */
interface EventProviderInterface
{
    public function key(): string;

    /** Whether credentials/approval exist; unconfigured connectors are skipped, not faked. */
    public function isConfigured(): bool;

    /** @return list<array> raw provider events */
    public function fetchEvents(array $filters): array;

    public function fetchEvent(string $externalId): array;

    /** Map a raw provider event to the `events` columns (docs/database-design.md). */
    public function normalize(array $event): array;
}
