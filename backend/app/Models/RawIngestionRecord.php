<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class RawIngestionRecord extends Model
{
    protected $guarded = ['id'];
    // Email/document text is sensitive: encrypted at rest and purged after the retention window.
    protected $hidden = ['body'];

    protected function casts(): array
    {
        return [
            'body' => 'encrypted',
            'attachments_meta' => 'array',
            'expires_at' => 'datetime',
            'purged_at' => 'datetime',
        ];
    }

    public function sourceRecord(): BelongsTo
    {
        return $this->belongsTo(SourceRecord::class);
    }
}
