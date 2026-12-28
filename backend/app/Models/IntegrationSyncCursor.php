<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class IntegrationSyncCursor extends Model
{
    protected $guarded = ['id'];

    public const GMAIL_HISTORY_ID = 'gmail_history_id';

    public const GRAPH_DELTA_LINK = 'graph_delta_link';

    /** Zoho Mail: receivedTime (ms) of the newest inbox message already queued. */
    public const ZOHO_RECEIVED_TIME = 'zoho_received_time';

    public const GCAL_SYNC_TOKEN = 'gcal_sync_token';

    protected function casts(): array
    {
        return ['established_at' => 'datetime'];
    }

    public function connectedAccount(): BelongsTo
    {
        return $this->belongsTo(ConnectedAccount::class);
    }
}
