<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class UserPreference extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return [
            'notification_settings' => 'array',
            'default_reminder_offsets' => 'array',
            'category_reminder_offsets' => 'array',
            'calendar_sync_enabled' => 'boolean',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
