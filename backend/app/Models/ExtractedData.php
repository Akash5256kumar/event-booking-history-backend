<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class ExtractedData extends Model
{
    protected $table = 'extracted_data';

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return [
            'is_booking' => 'boolean',
            'confidence' => 'float',
            'payload' => 'array',
            'missing_fields' => 'array',
            'validation_errors' => 'array',
        ];
    }

    public function sourceRecord(): BelongsTo
    {
        return $this->belongsTo(SourceRecord::class);
    }

    public function booking(): BelongsTo
    {
        return $this->belongsTo(Booking::class);
    }
}
