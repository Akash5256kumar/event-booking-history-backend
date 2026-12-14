<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class IntegrationSubscription extends Model
{
    protected $guarded = ['id'];

    protected $hidden = ['client_state'];

    protected function casts(): array
    {
        return [
            'client_state' => 'encrypted',
            'expires_at' => 'datetime',
            'last_renewed_at' => 'datetime',
            'last_notification_at' => 'datetime',
        ];
    }

    public function connectedAccount(): BelongsTo
    {
        return $this->belongsTo(ConnectedAccount::class);
    }
}
