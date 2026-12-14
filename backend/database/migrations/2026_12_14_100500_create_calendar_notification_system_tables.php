<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('connected_calendars', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('connected_account_id')->constrained()->cascadeOnDelete();
            $table->string('provider', 30); // google_calendar | apple_eventkit
            $table->string('external_calendar_id', 191);
            $table->string('name')->nullable();
            $table->boolean('is_primary')->default(false);
            $table->boolean('sync_enabled')->default(true);
            $table->timestamp('last_synced_at')->nullable();
            $table->timestamps();
            $table->unique(['connected_account_id', 'external_calendar_id'], 'connected_calendars_account_ext_unique');
        });

        // Stored separately from bookings; never auto-converted into bookings (spec §17).
        Schema::create('calendar_events', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('connected_calendar_id')->constrained()->cascadeOnDelete();
            $table->string('external_event_id', 191);
            $table->string('title')->nullable();
            $table->timestamp('start_datetime')->nullable()->index();
            $table->timestamp('end_datetime')->nullable();
            $table->boolean('all_day')->default(false);
            $table->string('location', 500)->nullable();
            $table->string('status', 20)->default('confirmed');
            $table->string('etag', 191)->nullable();
            $table->timestamps();
            $table->unique(['connected_calendar_id', 'external_event_id'], 'calendar_events_calendar_ext_unique');
        });

        Schema::create('notifications', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('type', 40)->index();
            $table->string('title');
            $table->string('body', 1000)->nullable();
            $table->json('data')->nullable();
            $table->string('dedupe_key', 191)->nullable();
            $table->timestamp('read_at')->nullable();
            $table->timestamps();
            $table->unique(['user_id', 'dedupe_key']);
            $table->index(['user_id', 'read_at']);
        });

        Schema::create('notification_logs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('notification_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_device_id')->nullable()->constrained()->nullOnDelete();
            $table->string('channel', 20)->default('fcm');
            $table->string('status', 20); // sent | failed | skipped
            $table->string('provider_message_id', 191)->nullable();
            $table->string('error', 500)->nullable();
            $table->timestamp('attempted_at');
            $table->timestamps();
        });

        Schema::create('user_reminders', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('remindable_type', 20); // booking | event
            $table->unsignedBigInteger('remindable_id');
            $table->unsignedInteger('offset_minutes');
            $table->timestamp('remind_at')->index();
            $table->string('status', 20)->default('scheduled')->index();
            $table->string('source', 20)->default('default'); // default | custom
            $table->timestamp('sent_at')->nullable();
            $table->foreignId('notification_id')->nullable()->constrained()->nullOnDelete();
            $table->timestamps();
            // Spec §19: no duplicate reminders.
            $table->unique(['user_id', 'remindable_type', 'remindable_id', 'offset_minutes'], 'user_reminders_unique');
        });

        Schema::create('audit_logs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('actor_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('actor_type', 20); // user | admin | system
            $table->string('action', 80)->index();
            $table->string('subject_type', 60)->nullable();
            $table->unsignedBigInteger('subject_id')->nullable();
            $table->string('ip_address', 45)->nullable();
            $table->string('user_agent', 255)->nullable();
            $table->json('metadata')->nullable(); // never secrets or message content
            $table->timestamp('created_at')->nullable()->index();
            $table->index(['subject_type', 'subject_id']);
        });

        Schema::create('app_settings', function (Blueprint $table) {
            $table->id();
            $table->string('key', 100)->unique();
            $table->json('value')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('app_settings');
        Schema::dropIfExists('audit_logs');
        Schema::dropIfExists('user_reminders');
        Schema::dropIfExists('notification_logs');
        Schema::dropIfExists('notifications');
        Schema::dropIfExists('calendar_events');
        Schema::dropIfExists('connected_calendars');
    }
};
