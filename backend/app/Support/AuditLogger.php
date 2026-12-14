<?php

namespace App\Support;

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Database\Eloquent\Model;

/** Writes audit trail entries. Never pass tokens, email bodies or document content in $metadata. */
final class AuditLogger
{
    public static function log(string $action, ?User $actor = null, ?Model $subject = null, array $metadata = [], ?string $actorType = null): void
    {
        $request = app()->runningInConsole() ? null : request();

        AuditLog::query()->create([
            'actor_id' => $actor?->id,
            'actor_type' => $actorType ?? ($actor === null ? 'system' : ($actor->isAdmin() ? 'admin' : 'user')),
            'action' => $action,
            'subject_type' => $subject ? class_basename($subject) : null,
            'subject_id' => $subject?->getKey(),
            'ip_address' => $request?->ip(),
            'user_agent' => $request ? substr((string) $request->userAgent(), 0, 255) : null,
            'metadata' => $metadata ?: null,
        ]);
    }
}
