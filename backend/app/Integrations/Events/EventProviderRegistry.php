<?php

namespace App\Integrations\Events;

use App\Contracts\EventProviderInterface;
use Illuminate\Contracts\Container\Container;

/** Resolves event connectors by provider key. */
class EventProviderRegistry
{
    /** @var array<string, class-string<EventProviderInterface>> */
    public const PROVIDERS = [
        'ticketmaster' => TicketmasterConnector::class,
        'predicthq' => PredictHQConnector::class,
        'allevents' => AllEventsConnector::class,
        'manual' => ManualEventProvider::class,
    ];

    public function __construct(private readonly Container $container) {}

    public function has(string $key): bool
    {
        return isset(self::PROVIDERS[$key]);
    }

    public function get(string $key): EventProviderInterface
    {
        if (! $this->has($key)) {
            throw new \InvalidArgumentException("Unknown event provider [{$key}]");
        }

        return $this->container->make(self::PROVIDERS[$key]);
    }

    /** @return list<string> */
    public function keys(): array
    {
        return array_keys(self::PROVIDERS);
    }
}
