<?php

namespace App\Providers;

use App\Listeners\AccountAlertSubscriber;
use App\Listeners\BookingLifecycleSubscriber;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\ServiceProvider;

class DiscoveryServiceProvider extends ServiceProvider
{
    public function boot(): void
    {
        Event::subscribe(AccountAlertSubscriber::class);
        Event::subscribe(BookingLifecycleSubscriber::class);
    }
}
