<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class IntegrationCredential extends Model
{
    protected $guarded = ['id'];

    // Tokens are encrypted at rest with APP_KEY and never serialised.
    protected $hidden = ['access_token', 'refresh_token'];

    protected function casts(): array
    {
        return [
            'access_token' => 'encrypted',
            'refresh_token' => 'encrypted',
            'expires_at' => 'datetime',
            'scopes' => 'array',
        ];
    }

    public function connectedAccount(): BelongsTo
    {
        return $this->belongsTo(ConnectedAccount::class);
    }

    public function isExpired(int $skewSeconds = 120): bool
    {
        return $this->expires_at !== null && $this->expires_at->subSeconds($skewSeconds)->isPast();
    }
}
