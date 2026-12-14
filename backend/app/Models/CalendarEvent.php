<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class CalendarEvent extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['start_datetime' => 'datetime', 'end_datetime' => 'datetime', 'all_day' => 'boolean'];
    }

    public function calendar(): BelongsTo
    {
        return $this->belongsTo(ConnectedCalendar::class, 'connected_calendar_id');
    }
}
