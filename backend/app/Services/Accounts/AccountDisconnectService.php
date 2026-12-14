<?php

namespace App\Services\Accounts;

use App\Enums\AccountStatus;
use App\Integrations\Email\EmailProviderManager;
use App\Models\Booking;
use App\Models\BookingSource;
use App\Models\ConnectedAccount;
use App\Models\SourceMessage;
use App\Models\SourceRecord;
use App\Support\AuditLogger;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Throwable;

/** Disconnects an account: provider revocation (best effort) + local credential removal. */
class AccountDisconnectService
{
    public function __construct(private readonly EmailProviderManager $providers) {}

    public function disconnect(ConnectedAccount $account, bool $deleteData = false): void
    {
        $account->loadMissing(['user', 'credential']);
        $this->revokeQuietly($account);

        DB::transaction(function () use ($account, $deleteData) {
            $account->credential()->delete();
            $account->subscriptions()->delete();
            $account->cursors()->delete();
            $account->forceFill([
                'status' => AccountStatus::Disconnected,
                'sync_enabled' => false,
                'cursor_established_at' => null,
                'consecutive_failures' => 0,
            ])->save();

            $deleted = $deleteData ? $this->deleteImportedData($account) : ['bookings' => 0, 'messages' => 0];

            AuditLogger::log('connected_account.disconnected', $account->user, $account, [
                'provider' => $account->provider,
                'delete_data' => $deleteData,
                'bookings_deleted' => $deleted['bookings'],
                'messages_deleted' => $deleted['messages'],
            ]);
        });
    }

    /** Never throws: account deletion/disconnection must not be blocked by the provider. */
    public function revokeQuietly(ConnectedAccount $account): void
    {
        try {
            if ($account->provider === 'google_calendar') {
                $token = $account->credential?->refresh_token ?? $account->credential?->access_token;
                if ($token !== null) {
                    Http::asForm()->timeout(5)->post(config('integrations.gmail.revoke_url'), ['token' => $token]);
                }

                return;
            }
            $this->providers->forAccount($account)->revoke($account);
        } catch (Throwable $e) {
            Log::info('email.revoke_failed', ['account_id' => $account->id, 'error' => $e::class]);
        }
    }

    /**
     * Removes messages imported via this account and bookings whose ONLY evidence came from it
     * (booking_sources → source_records → source_messages). Bookings that also have evidence
     * from another account or a document are kept.
     *
     * @return array{bookings: int, messages: int}
     */
    private function deleteImportedData(ConnectedAccount $account): array
    {
        $messageIds = SourceMessage::query()->select('id')->where('connected_account_id', $account->id);
        $recordIds = SourceRecord::query()->select('id')->whereIn('source_message_id', $messageIds);

        $candidateBookings = BookingSource::query()->select('booking_id')->whereIn('source_record_id', $recordIds);
        $bookingsWithOtherSources = BookingSource::query()->select('booking_id')
            ->whereIn('booking_id', $candidateBookings)
            ->whereNotIn('source_record_id', $recordIds);

        $bookingIds = Booking::withTrashed()
            ->where('user_id', $account->user_id)
            ->whereIn('id', $candidateBookings)
            ->whereNotIn('id', $bookingsWithOtherSources)
            ->pluck('id');

        $bookings = $bookingIds->isEmpty() ? 0 : Booking::withTrashed()->whereIn('id', $bookingIds)->forceDelete();

        // source_records.source_message_id is nullOnDelete, so delete records (and their raw
        // content / extractions via cascade) explicitly before the messages.
        SourceRecord::query()->whereIn('source_message_id', $messageIds)->delete();
        $messages = SourceMessage::query()->where('connected_account_id', $account->id)->delete();

        return ['bookings' => (int) $bookings, 'messages' => (int) $messages];
    }
}
