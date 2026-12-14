<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('event_categories', function (Blueprint $table) {
            $table->id();
            $table->string('slug', 60)->unique();
            $table->string('name', 80);
            $table->string('icon', 40)->nullable();
            $table->unsignedSmallInteger('sort_order')->default(0);
            $table->boolean('is_active')->default(true);
            $table->boolean('is_professional')->default(false);
            $table->timestamps();
        });

        // Public, global event records. Never carries per-user booking state (spec §16.5).
        Schema::create('events', function (Blueprint $table) {
            $table->id();
            $table->foreignId('provider_id')->constrained('integration_providers');
            $table->string('external_event_id', 191);
            $table->foreignId('event_category_id')->nullable()->constrained()->nullOnDelete();
            $table->string('title');
            $table->text('description')->nullable();
            $table->string('organizer')->nullable();
            $table->timestamp('start_datetime')->index();
            $table->timestamp('end_datetime')->nullable();
            $table->string('timezone', 64)->nullable();
            $table->string('venue')->nullable();
            $table->string('address', 500)->nullable();
            $table->string('city', 120)->nullable()->index();
            $table->string('state', 120)->nullable();
            $table->char('country', 2)->nullable()->index();
            $table->decimal('latitude', 10, 7)->nullable();
            $table->decimal('longitude', 10, 7)->nullable();
            $table->string('image_url', 1000)->nullable();
            $table->decimal('ticket_price', 12, 2)->nullable();
            $table->decimal('ticket_price_max', 12, 2)->nullable();
            $table->char('currency', 3)->nullable();
            $table->string('registration_url', 1000)->nullable();
            $table->string('event_status', 20)->default('scheduled')->index();
            $table->string('source_url', 1000)->nullable();
            // Cross-provider duplicate key: normalised title + date + city.
            $table->char('dedupe_hash', 64)->nullable()->index();
            $table->unsignedInteger('popularity_score')->default(0);
            $table->timestamp('first_discovered_at');
            $table->timestamp('last_verified_at')->nullable();
            $table->timestamps();
            $table->softDeletes();
            $table->unique(['provider_id', 'external_event_id']);
            $table->index(['country', 'city', 'start_datetime']);
        });

        // Every provider sighting of an event (one event may be listed by several providers).
        Schema::create('event_sources', function (Blueprint $table) {
            $table->id();
            $table->foreignId('event_id')->constrained()->cascadeOnDelete();
            $table->foreignId('integration_provider_id')->constrained();
            $table->string('external_event_id', 191);
            $table->string('source_url', 1000)->nullable();
            $table->timestamp('last_seen_at');
            $table->timestamps();
            $table->unique(['integration_provider_id', 'external_event_id']);
        });

        // Association between a user's booking and a public event (spec §16.5).
        Schema::create('event_bookings', function (Blueprint $table) {
            $table->id();
            $table->foreignId('event_id')->constrained()->cascadeOnDelete();
            $table->foreignId('booking_id')->constrained()->cascadeOnDelete();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('match_type', 20); // exact | probable | user_confirmed
            $table->decimal('confidence', 4, 3)->default(1);
            $table->timestamps();
            $table->unique(['event_id', 'booking_id']);
            $table->index(['user_id', 'event_id']);
        });

        Schema::create('user_event_interests', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('event_category_id')->constrained()->cascadeOnDelete();
            $table->timestamps();
            $table->unique(['user_id', 'event_category_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('user_event_interests');
        Schema::dropIfExists('event_bookings');
        Schema::dropIfExists('event_sources');
        Schema::dropIfExists('events');
        Schema::dropIfExists('event_categories');
    }
};
