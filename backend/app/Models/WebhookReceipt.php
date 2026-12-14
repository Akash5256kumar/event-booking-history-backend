<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\UniqueConstraintViolationException;

class WebhookReceipt extends Model
{
    protected $guarded = ['id'];

    public $timestamps = false;

    protected function casts(): array
    {
        return ['received_at' => 'datetime'];
    }

    /** Returns true the first time a (provider, key) pair is seen; false for duplicates. */
    public static function claim(string $provider, string $key): bool
    {
        try {
            static::query()->create(['provider' => $provider, 'receipt_key' => $key, 'received_at' => now()]);

            return true;
        } catch (UniqueConstraintViolationException) {
            return false;
        }
    }
}
