<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('user_profiles', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->unique()->constrained()->cascadeOnDelete();
            $table->string('phone', 32)->nullable();
            $table->string('avatar_path')->nullable();
            $table->string('city', 120)->nullable();
            $table->string('state', 120)->nullable();
            $table->char('country', 2)->default('IN');
            $table->string('timezone', 64)->default('Asia/Kolkata');
            $table->string('usage_type', 20)->default('personal');
            $table->string('organization', 160)->nullable();
            $table->string('job_title', 160)->nullable();
            $table->timestamps();
        });

        Schema::create('user_preferences', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->unique()->constrained()->cascadeOnDelete();
            $table->json('notification_settings')->nullable();
            $table->json('default_reminder_offsets')->nullable();
            $table->json('category_reminder_offsets')->nullable();
            $table->char('event_country', 2)->nullable();
            $table->string('event_city', 120)->nullable();
            $table->boolean('calendar_sync_enabled')->default(false);
            $table->string('locale', 10)->default('en');
            $table->timestamps();
        });

        Schema::create('user_devices', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            // FCM tokens are long; uniqueness is enforced on a sha256 hash.
            $table->text('fcm_token');
            $table->char('token_hash', 64)->unique();
            $table->string('platform', 10);
            $table->string('device_name', 120)->nullable();
            $table->string('app_version', 32)->nullable();
            $table->timestamp('last_seen_at')->nullable();
            $table->timestamps();
        });

        // One-time codes for email verification and password reset (hash only).
        Schema::create('verification_codes', function (Blueprint $table) {
            $table->id();
            $table->string('email')->index();
            $table->string('purpose', 30);
            $table->string('code_hash');
            $table->unsignedTinyInteger('attempts')->default(0);
            $table->timestamp('expires_at');
            $table->timestamp('consumed_at')->nullable();
            $table->timestamps();
            $table->index(['email', 'purpose']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('verification_codes');
        Schema::dropIfExists('user_devices');
        Schema::dropIfExists('user_preferences');
        Schema::dropIfExists('user_profiles');
    }
};
