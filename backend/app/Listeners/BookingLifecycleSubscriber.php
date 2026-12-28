<?php

namespace App\Listeners;

use App\Events\Bookings\BookingCancelled;
use App\Events\Bookings\BookingCreated;
use App\Events\Bookings\BookingUpdated;
use App\Jobs\Notifications\HandleBookingLifecycle;
use Illuminate\Events\Dispatcher;

/**
 * Reacts to booking domain events (fired after commit by the booking module): notification,
 * reminder (re)generation and event matching run in a queued job so the booking pipeline is
 * never blocked or failed by this module.
 *
 * Methods are named `on*` (not `handle*`) so Laravel's listener auto-discovery does not
 * register them a second time; registration happens in DiscoveryServiceProvider.
 */
class BookingLifecycleSubscriber
{
    public function onCreated(BookingCreated $event): void
    {
        HandleBookingLifecycle::dispatch($event->booking->id, HandleBookingLifecycle::CREATED, $event->changes, $event->needsVerification, $event->byUser);
    }

    public function onUpdated(BookingUpdated $event): void
    {
        HandleBookingLifecycle::dispatch($event->booking->id, HandleBookingLifecycle::UPDATED, $event->changes, $event->needsVerification, $event->byUser);
    }

    public function onCancelled(BookingCancelled $event): void
    {
        HandleBookingLifecycle::dispatch($event->booking->id, HandleBookingLifecycle::CANCELLED, $event->changes, $event->needsVerification);
    }

    public function subscribe(Dispatcher $events): array
    {
        return [
            BookingCreated::class => 'onCreated',
            BookingUpdated::class => 'onUpdated',
            BookingCancelled::class => 'onCancelled',
        ];
    }
}
