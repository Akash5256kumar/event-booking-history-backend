<?php

namespace App\Http\Controllers;

use App\Enums\DocumentStatus;
use App\Enums\DocumentType;
use App\Http\Resources\DocumentResource;
use App\Jobs\Processing\ProcessSourceRecord;
use App\Models\BookingDocument;
use App\Models\User;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Validator;
use Illuminate\Validation\Rule;

class DocumentsController extends Controller
{
    public function upload(Request $request): JsonResponse
    {
        $uploads = Validator::make($request->all(), [
            'file' => ['required', 'file', 'mimes:'.implode(',', config('booking.documents.mimes')), 'max:'.config('booking.documents.max_kb')],
        ]);
        if ($uploads->fails()) {
            throw new ApiException('UNSUPPORTED_FILE', 'Upload a supported PDF or image up to 10 MB.', 422, $uploads->errors()->toArray());
        }
        $data = $request->validate([
            'booking_id' => 'nullable|integer|required_if:extract,false,0',
            'document_type' => ['sometimes', 'required', Rule::enum(DocumentType::class)],
            // false: only attach the file to the booking; the AI does not read it.
            'extract' => 'sometimes|boolean',
        ]);
        $extract = $request->boolean('extract', true);
        $user = $request->user();
        $booking = isset($data['booking_id']) ? $user->bookings()->findOrFail($data['booking_id']) : null;
        $file = $request->file('file');
        $sha256 = hash_file('sha256', $file->getRealPath());
        $this->rejectDuplicate($user->documents()->where('sha256', $sha256), $booking?->id);
        $disk = config('booking.documents.disk');
        $path = $file->store('users/'.$user->id, ['disk' => $disk, 'visibility' => 'private']);
        if ($path === false) {
            throw new ApiException('STORAGE_UNAVAILABLE', 'Could not store this document.', 503);
        }

        try {
            [$document, $sourceId] = DB::transaction(function () use ($user, $file, $data, $booking, $disk, $path, $extract, $sha256): array {
                $document = $user->documents()->create([
                    'booking_id' => $booking?->id, 'disk' => $disk, 'path' => $path,
                    'original_name' => mb_substr($file->getClientOriginalName(), 0, 255), 'mime_type' => $file->getMimeType(),
                    'size_bytes' => $file->getSize(), 'sha256' => $sha256,
                    'document_type' => $data['document_type'] ?? DocumentType::Other,
                    'processing_status' => $extract ? DocumentStatus::Uploaded : DocumentStatus::Processed,
                ]);
                if (! $extract) {
                    return [$document, null];
                }
                $source = $document->sourceRecords()->create([
                    'user_id' => $user->id, 'source_type' => 'document', 'source_timestamp' => now(), 'status' => 'pending',
                ]);

                return [$document, $source->id];
            });
        } catch (\Throwable $error) {
            Storage::disk($disk)->delete($path);
            throw $error;
        }

        if ($sourceId !== null) {
            ProcessSourceRecord::dispatch($sourceId);
        }

        return ApiResponse::created(new DocumentResource($document->refresh()));
    }

    /**
     * Refuses a file the user already uploaded: anywhere when it is being read for
     * bookings, or on the same booking when it is only attached there.
     *
     * @param  HasMany<BookingDocument, User>  $sameFile
     */
    private function rejectDuplicate(HasMany $sameFile, ?int $bookingId): void
    {
        if ($bookingId !== null) {
            $sameFile->where('booking_id', $bookingId);
        }
        if ($sameFile->exists()) {
            throw new ApiException('DUPLICATE_DOCUMENT', $bookingId === null
                ? 'You have already uploaded this file.'
                : 'This file is already attached to this booking.', 409);
        }
    }

    public function index(Request $request): JsonResponse
    {
        $data = $request->validate(['booking_id' => 'sometimes|integer', 'page' => 'sometimes|integer|min:1']);
        $query = $request->user()->documents()->latest('id');
        if (isset($data['booking_id'])) {
            $request->user()->bookings()->findOrFail($data['booking_id']);
            $query->where('booking_id', $data['booking_id']);
        }

        return ApiResponse::paginated($query->paginate(20), DocumentResource::class);
    }

    public function show(Request $request, int $id): JsonResponse
    {
        return ApiResponse::success(new DocumentResource($request->user()->documents()->findOrFail($id)));
    }

    public function destroy(Request $request, int $id): JsonResponse
    {
        DB::transaction(function () use ($request, $id): void {
            /** @var BookingDocument $document */
            $document = $request->user()->documents()->lockForUpdate()->findOrFail($id);
            if (! Storage::disk($document->disk)->delete($document->path)) {
                throw new ApiException('STORAGE_UNAVAILABLE', 'Could not remove this document.', 503);
            }
            $document->sourceRecords()->delete();
            $document->delete();
        });

        return ApiResponse::success();
    }
}
