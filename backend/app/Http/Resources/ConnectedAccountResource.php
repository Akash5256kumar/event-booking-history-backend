<?php

namespace App\Http\Resources;

use App\Models\ConnectedAccount;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/** @mixin ConnectedAccount — never exposes credentials. */
class ConnectedAccountResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'provider' => $this->provider,
            'email' => $this->email,
            'display_name' => $this->display_name,
            'status' => $this->status?->value,
            'sync_enabled' => (bool) $this->sync_enabled,
            'connected_at' => $this->connected_at?->toIso8601String(),
            'cursor_established_at' => $this->cursor_established_at?->toIso8601String(),
            'last_synced_at' => $this->last_synced_at?->toIso8601String(),
            'last_sync_status' => $this->last_sync_status,
            'last_sync_message' => $this->last_sync_message,
            'is_sandbox' => (bool) $this->is_sandbox,
            'latest_history_sync' => SyncLogResource::make($this->whenLoaded('latestHistorySync')),
            'recent_syncs' => SyncLogResource::collection($this->whenLoaded('syncLogs')),
        ];
    }
}
