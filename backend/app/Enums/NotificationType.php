<?php

namespace App\Enums;

enum NotificationType: string
{
    case BookingDetected = 'booking_detected';
    case BookingModified = 'booking_modified';
    case BookingCancelled = 'booking_cancelled';
    case BookingReminder = 'booking_reminder';
    case EventReminder = 'event_reminder';
    case EventRecommended = 'event_recommended';
    case SyncFailed = 'sync_failed';
    case AccountReauthRequired = 'account_reauth_required';
    case HistoryImportCompleted = 'history_import_completed';

    /** @return list<string> */
    public static function values(): array
    {
        return array_column(self::cases(), 'value');
    }
}
