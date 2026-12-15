<?php

namespace App\Services\Ingestion;

use App\Data\NormalizedMessage;
use App\Models\ConnectedAccount;
use Carbon\CarbonImmutable;
use Throwable;

/**
 * Spec §3 historical-data rule + cheap pre-filter. Returns an ignore reason, or null when the
 * message should enter the extraction pipeline.
 */
class MessageEligibility
{
    public const BEFORE_CONNECTION = 'before_connection';

    public const FORWARDED_BEFORE_CONNECTION = 'forwarded_before_connection';

    public const PREFILTER = 'prefilter';

    public function ignoreReason(ConnectedAccount $account, NormalizedMessage $message, bool $includeHistory = false): ?string
    {
        $established = $account->cursor_established_at;
        if ($established === null) {
            return self::BEFORE_CONNECTION; // no cursor yet → nothing is eligible
        }

        if (! $includeHistory) {
            $threshold = CarbonImmutable::parse($established);
            if ($message->receivedAt === null || $message->receivedAt->lt($threshold)) {
                return self::BEFORE_CONNECTION;
            }

            $original = $this->forwardedOriginalDate($message);
            $tolerance = (int) config('booking.historical_tolerance_minutes', 10);
            if ($original !== null && $original->lt($threshold->subMinutes($tolerance))) {
                return self::FORWARDED_BEFORE_CONNECTION;
            }
        }

        if (! $this->hasPdf($message) && ! $this->matchesKeywords($message)) {
            return self::PREFILTER;
        }

        return null;
    }

    public function hasPdf(NormalizedMessage $message): bool
    {
        foreach ($message->attachments as $a) {
            if ($a['mime_type'] === 'application/pdf' || str_ends_with(strtolower($a['filename']), '.pdf')) {
                return true;
            }
        }

        return false;
    }

    public function matchesKeywords(NormalizedMessage $message): bool
    {
        $haystack = mb_strtolower(implode("\n", [$message->subject, $message->senderEmail, $message->senderName, mb_substr($message->textBody, 0, 20000)]));
        foreach (config('integrations.prefilter_keywords', []) as $keyword) {
            if (preg_match('/(?<![\p{L}\p{N}])'.preg_quote(mb_strtolower($keyword), '/').'(?![\p{L}\p{N}])/u', $haystack)) {
                return true;
            }
        }

        return false;
    }

    /** Original send date inside a forwarded message ("---- Forwarded message ----" / "Original Message"). */
    public function forwardedOriginalDate(NormalizedMessage $message): ?CarbonImmutable
    {
        $body = $message->textBody;
        $isForward = preg_match('/^\s*(fwd?|fw)\s*:/i', (string) $message->subject)
            || preg_match('/(forwarded message|original message|begin forwarded message)/i', $body);
        if (! $isForward) {
            return null;
        }
        if (! preg_match('/(?:forwarded message|original message|begin forwarded message).*?^\s*(?:date|sent)\s*:\s*(.+?)\s*$/ims', $body, $m)
            && ! preg_match('/^\s*(?:date|sent)\s*:\s*(.+?)\s*$/im', $body, $m)) {
            return null;
        }
        $value = preg_replace('/\s+at\s+/i', ' ', $m[1]) ?? $m[1];
        try {
            return CarbonImmutable::parse($value)->utc();
        } catch (Throwable) {
            return null;
        }
    }
}
