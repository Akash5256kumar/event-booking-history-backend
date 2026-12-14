<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

class SourceMessage extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['subject' => 'encrypted', 'received_at' => 'datetime', 'processed_at' => 'datetime'];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function connectedAccount(): BelongsTo
    {
        return $this->belongsTo(ConnectedAccount::class);
    }

    public function sourceRecord(): HasOne
    {
        return $this->hasOne(SourceRecord::class);
    }
}
