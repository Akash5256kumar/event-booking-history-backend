<?php

use App\Providers\AppServiceProvider;
use App\Providers\BookingServiceProvider;
use App\Providers\DiscoveryServiceProvider;
use App\Providers\IntegrationServiceProvider;

return [
    AppServiceProvider::class,
    IntegrationServiceProvider::class,
    BookingServiceProvider::class,
    DiscoveryServiceProvider::class,
];
