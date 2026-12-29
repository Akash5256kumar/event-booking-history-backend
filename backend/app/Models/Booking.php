<?php

namespace App\Models;

use App\Enums\BookingCategory;
use App\Enums\BookingStatus;
use App\Enums\BookingTimeline;
use App\Enums\PaymentStatus;
use App\Services\Bookings\BookingLifecycle;
use Carbon\CarbonInterface;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;
use Illuminate\Database\Eloquent\SoftDeletes;

class Booking extends Model
{
    use HasFactory, SoftDeletes;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return [
            'category' => BookingCategory::class,
            'booking_status' => BookingStatus::class,
            'payment_status' => PaymentStatus::class,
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

    /** Latest change an operator email applied (time, gate, platform, cancellation…); unconfirmed ones excluded. */
    public function latestChange(): HasOne
    {
        return $this->hasOne(BookingStatusHistory::class)->ofMany(['id' => 'max'], fn (Builder $query) => $query
            ->where('changed_by', 'system')
            ->whereNotNull('changes')
            ->whereNotLike('reason', 'Pending verification%'));
    }

    public function eventLinks(): HasMany
    {
        return $this->hasMany(EventBooking::class);
    }

    /** Reminders live in user_reminders (remindable_type = 'booking'); read-only here. */
    public function reminders(): HasMany
    {
        return $this->hasMany(UserReminder::class, 'remindable_id')->where('remindable_type', 'booking')->orderBy('remind_at');
    }

    /** Server-computed timeline (docs/CONTRACTS.md §2), see BookingLifecycle. */
    protected function timeline(): Attribute
    {
        return Attribute::get(fn () => app(BookingLifecycle::class)->timelineFor($this));
    }

    /** SQL timeline filter; same rules as BookingLifecycle::timeline(). */
    public function scopeTimeline(Builder $query, BookingTimeline|string $timeline, ?CarbonInterface $now = null): Builder
    {
        $timeline = $timeline instanceof BookingTimeline ? $timeline : BookingTimeline::from($timeline);

        return app(BookingLifecycle::class)->applyTimelineScope($query, $timeline, $now);
    }

    /** Owner scope — every user-facing query must go through this. */
    public function scopeOwnedBy(Builder $query, User|int $user): Builder
    {
        return $query->where('user_id', $user instanceof User ? $user->id : $user);
    }
}
