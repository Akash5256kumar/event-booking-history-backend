<?php

namespace App\Models;

use App\Enums\SourceType;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class SourceRecord extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return [
            'source_type' => SourceType::class,
            'source_timestamp' => 'datetime',
            'is_history_import' => 'boolean',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function sourceMessage(): BelongsTo
    {
        return $this->belongsTo(SourceMessage::class);
    }

    public function document(): BelongsTo
    {
        return $this->belongsTo(BookingDocument::class, 'booking_document_id');
    }

    public function raw(): HasOne
    {
        return $this->hasOne(RawIngestionRecord::class);
    }

    public function bookingSources(): HasMany
    {
        return $this->hasMany(BookingSource::class);
    }

    public function extractions(): HasMany
    {
        return $this->hasMany(ExtractedData::class);
    }
}
