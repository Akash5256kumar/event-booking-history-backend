<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class IntegrationProvider extends Model
{
    protected $guarded = ['id'];

    protected function casts(): array
    {
        return ['config' => 'array', 'is_enabled' => 'boolean', 'last_synced_at' => 'datetime'];
    }

    public static function byKey(string $key): self
    {
        return static::query()->where('key', $key)->firstOrFail();
    }

    public function connectedAccounts(): HasMany
    {
        return $this->hasMany(ConnectedAccount::class);
    }

    public function events(): HasMany
    {
        return $this->hasMany(Event::class, 'provider_id');
    }
}
