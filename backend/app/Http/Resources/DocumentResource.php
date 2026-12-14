<?php

namespace App\Http\Resources;

use App\Models\BookingDocument;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\Storage;

/** @mixin BookingDocument */
class DocumentResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $expires = now()->addMinutes((int) config('booking.documents.signed_url_minutes'));

        return [
            ...$this->resource->only(['id', 'booking_id', 'original_name', 'mime_type', 'size_bytes', 'processing_error']),
            'document_type' => $this->document_type->value,
            'processing_status' => $this->processing_status->value,
            'download_url' => Storage::disk($this->disk)->temporaryUrl($this->path, $expires),
            'download_url_expires_at' => $expires->toIso8601String(),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
