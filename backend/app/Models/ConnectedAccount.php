<?php

namespace App\Models;

use App\Enums\AccountStatus;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class ConnectedAccount extends Model
{
    use HasFactory;

    protected $guarded = ['id'];

    protected function casts(): array
    {
        return [
            'status' => AccountStatus::class,
            'sync_enabled' => 'boolean',
            'is_sandbox' => 'boolean',
            'scopes' => 'array',
            'provider_metadata' => 'array',
            'connected_at' => 'datetime',
            'cursor_established_at' => 'datetime',
            'last_synced_at' => 'datetime',
            'last_error_at' => 'datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }

    public function integrationProvider(): BelongsTo
    {
        return $this->belongsTo(IntegrationProvider::class);
    }

    public function credential(): HasOne
    {
        return $this->hasOne(IntegrationCredential::class);
    }

    public function subscriptions(): HasMany
    {
        return $this->hasMany(IntegrationSubscription::class);
    }

    public function cursors(): HasMany
    {
        return $this->hasMany(IntegrationSyncCursor::class);
    }

    public function syncLogs(): HasMany
    {
        return $this->hasMany(SyncLog::class);
    }

    public function latestHistorySync(): HasOne
    {
        return $this->hasOne(SyncLog::class)->ofMany(['id' => 'max'], fn (Builder $query) => $query->where('trigger', 'history'));
    }

    public function sourceMessages(): HasMany
    {
        return $this->hasMany(SourceMessage::class);
    }

    public function calendars(): HasMany
    {
        return $this->hasMany(ConnectedCalendar::class);
    }

    public function cursor(string $type): ?IntegrationSyncCursor
    {
        return $this->cursors()->where('cursor_type', $type)->first();
    }

    public function isSyncable(): bool
    {
        return $this->sync_enabled && $this->status === AccountStatus::Active;
    }

    /** Active accounts and accounts in a transient error streak keep syncing (so they can recover). */
    public function canSync(): bool
    {
        return $this->sync_enabled && in_array($this->status, [AccountStatus::Active, AccountStatus::Error], true);
    }

    /**
     * Persist a provider sync cursor. When $establishedAt is given this is the account's
     * initial cursor (spec §3): the account's cursor_established_at is set once and never moved.
     */
    public function storeCursor(string $type, string $value, ?\DateTimeInterface $establishedAt = null): IntegrationSyncCursor
    {
        $cursor = $this->cursors()->firstOrNew(['cursor_type' => $type]);
        $cursor->cursor_value = $value;
        if ($establishedAt !== null || ! $cursor->exists) {
            $cursor->established_at = $establishedAt ?? now();
        }
        $cursor->save();

        if ($establishedAt !== null && $this->cursor_established_at === null) {
            $this->forceFill(['cursor_established_at' => $establishedAt])->save();
        }

        return $cursor;
    }

    public function scopeSyncable(Builder $query): Builder
    {
        return $query->where('sync_enabled', true)
            ->whereIn('status', [AccountStatus::Active->value, AccountStatus::Error->value]);
    }
}
