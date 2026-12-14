<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

class Booking extends Model
{
    use HasFactory, SoftDeletes;

    protected $guarded = ['id'];
    protected function casts(): array
    {
        return [
            'category' => \App\Enums\BookingCategory::class,
            'booking_status' => \App\Enums\BookingStatus::class,
            'payment_status' => \App\Enums\PaymentStatus::class,
            'booking_date' => 'date',
            'start_datetime' => 'datetime',
            'end_datetime' => 'datetime',
            'price' => 'decimal:2',
            'confidence_score' => 'float',
            'needs_verification' => 'boolean',
            'verified_at' => 'datetime',
            'status_changed_at' => 'datetime',
            'metadata' => 'array',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function sources(): HasMany
    {
        return $this->hasMany(BookingSource::class);
    }

    public function documents(): HasMany
    {
        return $this->hasMany(BookingDocument::class);
    }

    public function statusHistory(): HasMany
    {
        return $this->hasMany(BookingStatusHistory::class)->orderByDesc('id');
    }

    public function eventLinks(): HasMany
    {
        return $this->hasMany(EventBooking::class);
    }

    /** Owner scope — every user-facing query must go through this. */
    public function scopeOwnedBy(Builder $query, User|int $user): Builder
    {
        return $query->where('user_id', $user instanceof User ? $user->id : $user);
    }
}
