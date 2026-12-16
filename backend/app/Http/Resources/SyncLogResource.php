<?php

namespace App\Http\Resources;

use App\Models\SyncLog;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin SyncLog */
class SyncLogResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'trigger' => $this->trigger,
            'status' => $this->status?->value,
            'started_at' => $this->started_at?->toIso8601String(),
            'finished_at' => $this->finished_at?->toIso8601String(),
            'messages_seen' => $this->messages_seen,
            'messages_checked' => $this->messages_checked,
            'messages_processed' => $this->messages_processed,
            'bookings_created' => $this->bookings_created,
            'bookings_updated' => $this->bookings_updated,
            'error_message' => $this->error_message,
            'completed_at' => $this->completed_at?->toIso8601String(),
        ];
    }
}
