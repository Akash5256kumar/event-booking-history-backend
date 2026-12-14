<?php

namespace App\Jobs\Processing;

use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;

/**
 * Pipeline entrypoint (docs/CONTRACTS.md §5): classify → extract → validate → dedupe → upsert booking.
 * PLACEHOLDER — owned and implemented by the booking-intelligence module.
 */
class ProcessSourceRecord implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    public function __construct(public readonly int $sourceRecordId) {}

    public function handle(): void {}
}
