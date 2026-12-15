<?php

namespace App\Providers;

use Anthropic\Client;
use App\Contracts\BookingExtractionInterface;
use App\Services\Bookings\BookingLifecycle;
use App\Services\Extraction\AnthropicBookingExtractor;
use App\Services\Extraction\HeuristicBookingExtractor;
use App\Services\Extraction\OpenAiBookingExtractor;
use Illuminate\Support\ServiceProvider;

class BookingServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->singleton(BookingLifecycle::class, fn () => BookingLifecycle::fromConfig());
        $this->app->when(AnthropicBookingExtractor::class)->needs(Client::class)
            ->give(fn () => new Client(apiKey: config('booking.ai.api_key')));
        $this->app->when(AnthropicBookingExtractor::class)->needs('$model')->giveConfig('booking.ai.model');
        $this->app->bind(BookingExtractionInterface::class, fn ($app) => $app->make(match (config('booking.ai.provider')) {
            'openai' => OpenAiBookingExtractor::class,
            'anthropic' => AnthropicBookingExtractor::class,
            'heuristic' => HeuristicBookingExtractor::class,
            default => throw new \LogicException('Unknown booking extraction provider.'),
        }));
    }
}
