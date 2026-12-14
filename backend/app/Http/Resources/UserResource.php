<?php

namespace App\Http\Resources;

use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\Storage;

/** @mixin User — expects `profile` loaded. */
class UserResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $profile = $this->relationLoaded('profile') ? $this->profile : null;

        return [
            'id' => $this->id,
            'name' => $this->name,
            'email' => $this->email,
            'email_verified' => $this->email_verified_at !== null,
            'email_verified_at' => $this->email_verified_at?->toIso8601String(),
            'role' => $this->role?->value ?? 'user',
            'onboarding_completed' => $this->onboarding_completed_at !== null,
            'has_password' => $this->password !== null,
            'profile' => [
                'phone' => $profile?->phone,
                'city' => $profile?->city,
                'state' => $profile?->state,
                'country' => $profile?->country ?? config('booking.default_country'),
                'timezone' => $profile?->timezone ?? config('booking.default_timezone'),
                'usage_type' => $profile?->usage_type?->value ?? 'personal',
                'organization' => $profile?->organization,
                'job_title' => $profile?->job_title,
                'avatar_url' => $profile?->avatar_path ? Storage::url($profile->avatar_path) : null,
            ],
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
