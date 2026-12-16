<?php

namespace App\Services\Bookings;

use App\Enums\DocumentStatus;
use App\Enums\DocumentType;
use App\Models\Booking;
use App\Services\Extraction\AttachmentTextExtractor;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

/**
 * Keeps the PDF/image attachments of a booking email (e-tickets, boarding passes, QR codes,
 * vouchers) as booking documents, so the user can open them in the app instead of the inbox.
 * The raw email copy is purged after the retention period; these stay until the user deletes them.
 */
class EmailAttachmentArchiver
{
    /**
     * @param  list<array{filename?: ?string, mime_type?: ?string, content_base64?: ?string}>  $attachments
     * @return int number of new documents stored
     */
    public function archive(Booking $booking, array $attachments): int
    {
        $disk = (string) config('booking.documents.disk');
        $maxBytes = (int) config('booking.documents.max_kb') * 1024;
        $known = $booking->documents()->pluck('sha256')->filter()->all();
        $stored = 0;

        foreach ($attachments as $attachment) {
            $mime = strtolower((string) ($attachment['mime_type'] ?? ''));
            if (! AttachmentTextExtractor::isPdf($mime) && ! AttachmentTextExtractor::isImage($mime)) {
                continue;
            }
            $content = base64_decode((string) ($attachment['content_base64'] ?? ''), true);
            if ($content === false || $content === '' || strlen($content) > $maxBytes) {
                continue;
            }
            $hash = hash('sha256', $content);
            if (in_array($hash, $known, true)) {
                continue;
            }

            $name = $this->filename($attachment['filename'] ?? null, $mime);
            $path = 'users/'.$booking->user_id.'/email/'.Str::uuid().'.'.pathinfo($name, PATHINFO_EXTENSION);
            if (! Storage::disk($disk)->put($path, $content, ['visibility' => 'private'])) {
                continue;
            }

            $booking->documents()->create([
                'user_id' => $booking->user_id, 'disk' => $disk, 'path' => $path,
                'original_name' => $name, 'mime_type' => $mime, 'size_bytes' => strlen($content), 'sha256' => $hash,
                'document_type' => $this->type($name), 'processing_status' => DocumentStatus::Processed,
            ]);
            $known[] = $hash;
            $stored++;
        }

        return $stored;
    }

    private function filename(?string $name, string $mime): string
    {
        $name = trim(basename(str_replace('\\', '/', (string) $name)));
        $extension = match (true) {
            AttachmentTextExtractor::isPdf($mime) => 'pdf',
            default => Str::after($mime, 'image/') ?: 'jpg',
        };
        if ($name === '') {
            $name = 'attachment.'.$extension;
        } elseif (pathinfo($name, PATHINFO_EXTENSION) === '') {
            $name .= '.'.$extension;
        }

        return mb_substr($name, 0, 255);
    }

    private function type(string $name): DocumentType
    {
        $name = strtolower($name);

        return match (true) {
            Str::contains($name, ['ticket', 'boarding', 'pass', 'eticket', 'e-ticket', 'qr']) => DocumentType::Ticket,
            Str::contains($name, ['itinerary', 'trip']) => DocumentType::Itinerary,
            Str::contains($name, ['voucher', 'hotel']) => DocumentType::HotelVoucher,
            Str::contains($name, ['invoice', 'receipt', 'bill']) => DocumentType::Invoice,
            default => DocumentType::Other,
        };
    }
}
