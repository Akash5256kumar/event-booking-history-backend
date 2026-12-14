<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\Crypt;

class RawIngestionRecord extends Model
{
    protected $guarded = ['id'];

    // Email/document text is sensitive: encrypted at rest and purged after the retention window.
    protected $hidden = ['body', 'attachments_meta'];

    protected function casts(): array
    {
        return [
            'body' => 'encrypted',
            'expires_at' => 'datetime',
            'purged_at' => 'datetime',
        ];
    }

    protected function attachmentsMeta(): Attribute
    {
        return Attribute::make(
            get: function (?string $value): ?array {
                $decoded = $value === null ? null : json_decode($value, true, flags: JSON_THROW_ON_ERROR);

                return isset($decoded['encrypted'])
                    ? json_decode(Crypt::decryptString($decoded['encrypted']), true, flags: JSON_THROW_ON_ERROR)
                    : $decoded;
            },
            set: fn (?array $value) => $value === null ? null : json_encode([
                'encrypted' => Crypt::encryptString(json_encode($value, JSON_THROW_ON_ERROR)),
            ], JSON_THROW_ON_ERROR),
        );
    }

    public function sourceRecord(): BelongsTo
    {
        return $this->belongsTo(SourceRecord::class);
    }
}
