<?php

namespace App\Services\Privacy;

use App\Http\Resources\ConnectedAccountResource;
use App\Http\Resources\PreferencesResource;
use App\Http\Resources\UserResource;
use App\Models\Booking;
use App\Models\BookingDocument;
use App\Models\User;
use App\Models\UserNotification;
use App\Models\UserReminder;

/** Spec §23 data export: everything we hold about the user, without credentials or file bytes. */
class DataExportService
{
    public function export(User $user): array
    {
        $user->loadMissing(['profile', 'preference', 'interests']);

        return [
            'exported_at' => now()->toIso8601String(),
            'profile' => (new UserResource($user))->resolve(),
            'preferences' => (new PreferencesResource($user))->resolve(),
            'connected_accounts' => ConnectedAccountResource::collection($user->connectedAccounts()->get())->resolve(),
            'bookings' => Booking::withTrashed()->where('user_id', $user->id)->orderBy('id')->get()
                ->map(fn (Booking $b) => [
                    'id' => $b->id, 'title' => $b->title, 'category' => $b->category?->value, 'subcategory' => $b->subcategory,
                    'provider' => $b->provider, 'booking_reference' => $b->booking_reference,
                    'booking_date' => $b->booking_date?->toDateString(),
                    'start_datetime' => $b->start_datetime?->toIso8601String(), 'end_datetime' => $b->end_datetime?->toIso8601String(),
                    'timezone' => $b->timezone, 'location' => $b->location, 'destination' => $b->destination,
                    'venue' => $b->venue, 'address' => $b->address, 'price' => $b->price, 'currency' => $b->currency,
                    'payment_status' => $b->payment_status?->value, 'booking_status' => $b->booking_status?->value,
                    'metadata' => $b->metadata, 'created_at' => $b->created_at?->toIso8601String(),
                    'deleted_at' => $b->deleted_at?->toIso8601String(),
                ])->all(),
            'documents' => BookingDocument::query()->where('user_id', $user->id)->orderBy('id')->get()
                ->map(fn (BookingDocument $d) => [
                    'id' => $d->id, 'booking_id' => $d->booking_id, 'original_name' => $d->original_name,
                    'mime_type' => $d->mime_type, 'size_bytes' => $d->size_bytes,
                    'document_type' => $d->document_type?->value, 'processing_status' => $d->processing_status?->value,
                    'created_at' => $d->created_at?->toIso8601String(),
                ])->all(),
            'notifications' => UserNotification::query()->where('user_id', $user->id)->orderBy('id')->get()
                ->map(fn (UserNotification $n) => [
                    'id' => $n->id, 'type' => $n->type, 'title' => $n->title, 'body' => $n->body, 'data' => $n->data,
                    'read_at' => $n->read_at?->toIso8601String(), 'created_at' => $n->created_at?->toIso8601String(),
                ])->all(),
            'reminders' => UserReminder::query()->where('user_id', $user->id)->orderBy('id')->get()
                ->map(fn (UserReminder $r) => [
                    'id' => $r->id, 'remindable_type' => $r->remindable_type, 'remindable_id' => $r->remindable_id,
                    'offset_minutes' => $r->offset_minutes, 'remind_at' => $r->remind_at?->toIso8601String(),
                    'status' => $r->status?->value, 'source' => $r->source,
                ])->all(),
        ];
    }
}
