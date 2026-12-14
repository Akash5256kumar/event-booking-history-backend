<?php

namespace App\Services\Privacy;

use App\Models\BookingDocument;
use App\Models\ConnectedAccount;
use App\Models\User;
use App\Models\VerificationCode;
use App\Services\Accounts\AccountDisconnectService;
use App\Support\ApiException;
use App\Support\AuditLogger;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Storage;
use Throwable;

/** Spec §23: account deletion with provider revocation and private file removal. */
class AccountDeletionService
{
    public function __construct(private readonly AccountDisconnectService $accounts) {}

    public function delete(User $user): void
    {
        BookingDocument::withTrashed()->where('user_id', $user->id)->select(['id', 'disk', 'path'])
            ->each(function (BookingDocument $doc) {
                try {
                    $disk = Storage::disk($doc->disk ?: config('booking.documents.disk'));
                    if ($disk->exists($doc->path) && ! $disk->delete($doc->path)) {
                        throw new \RuntimeException('Storage rejected deletion.');
                    }
                } catch (Throwable $e) {
                    Log::warning('privacy.document_delete_failed', ['document_id' => $doc->id, 'error' => $e::class]);
                    throw new ApiException('STORAGE_UNAVAILABLE', 'Could not finish removing your documents. Try deleting the account again.', 503);
                }
            });

        $user->connectedAccounts()->with('credential')->get()
            ->each(fn (ConnectedAccount $account) => $this->accounts->revokeQuietly($account));

        DB::transaction(function () use ($user) {
            $user->tokens()->delete();
            VerificationCode::query()->where('email', $user->email)->delete();
            AuditLogger::log('user.deleted', null, $user, ['user_id' => $user->id], 'user');
            $user->delete(); // FK cascades remove profile, accounts, messages, bookings, …
        });
    }
}
