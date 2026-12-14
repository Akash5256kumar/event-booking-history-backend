<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('integration_providers', function (Blueprint $table) {
            $table->id();
            $table->string('key', 40)->unique(); // gmail, outlook, google_calendar, ticketmaster, predicthq, manual
            $table->string('name', 80);
            $table->string('type', 20); // email | calendar | events
            $table->boolean('is_enabled')->default(true);
            // configured | pending_authorization | disabled — reflects real credential availability.
            $table->string('status', 30)->default('pending_authorization');
            $table->json('config')->nullable(); // non-secret settings only
            $table->timestamp('last_synced_at')->nullable();
            $table->string('last_sync_status', 20)->nullable();
            $table->text('last_sync_message')->nullable();
            $table->timestamps();
        });

        Schema::create('connected_accounts', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('integration_provider_id')->constrained();
            $table->string('provider', 30)->index(); // denormalised key for fast filtering
            $table->string('external_account_id', 191);
            $table->string('email');
            $table->string('display_name')->nullable();
            $table->string('status', 30)->default('active')->index();
            $table->boolean('sync_enabled')->default(true);
            $table->boolean('is_sandbox')->default(false);
            $table->json('scopes')->nullable();
            $table->timestamp('connected_at')->nullable();
            // Spec §3: everything received before this instant is never imported.
            $table->timestamp('cursor_established_at')->nullable();
            $table->timestamp('last_synced_at')->nullable();
            $table->string('last_sync_status', 20)->nullable();
            $table->string('last_sync_message', 500)->nullable();
            $table->timestamp('last_error_at')->nullable();
            $table->unsignedInteger('consecutive_failures')->default(0);
            $table->timestamps();
            $table->unique(['provider', 'external_account_id', 'user_id'], 'connected_accounts_provider_external_user_unique');
        });

        Schema::create('integration_credentials', function (Blueprint $table) {
            $table->id();
            $table->foreignId('connected_account_id')->unique()->constrained()->cascadeOnDelete();
            $table->text('access_token');  // encrypted cast
            $table->text('refresh_token')->nullable(); // encrypted cast
            $table->string('token_type', 20)->default('Bearer');
            $table->timestamp('expires_at')->nullable();
            $table->json('scopes')->nullable();
            $table->timestamps();
        });

        Schema::create('integration_subscriptions', function (Blueprint $table) {
            $table->id();
            $table->foreignId('connected_account_id')->constrained()->cascadeOnDelete();
            $table->string('provider', 30);
            $table->string('provider_subscription_id', 191)->nullable();
            $table->string('resource', 255)->nullable();
            $table->text('client_state')->nullable(); // encrypted cast; Graph clientState secret
            $table->string('status', 20)->default('active');
            $table->timestamp('expires_at')->nullable()->index();
            $table->timestamp('last_renewed_at')->nullable();
            $table->timestamp('last_notification_at')->nullable();
            $table->timestamps();
            $table->index(['provider', 'provider_subscription_id'], 'integration_subs_provider_sub_idx');
        });

        Schema::create('integration_sync_cursors', function (Blueprint $table) {
            $table->id();
            $table->foreignId('connected_account_id')->constrained()->cascadeOnDelete();
            $table->string('cursor_type', 40); // gmail_history_id | graph_delta_link | gcal_sync_token
            $table->text('cursor_value');
            $table->timestamp('established_at');
            $table->timestamps();
            $table->unique(['connected_account_id', 'cursor_type'], 'sync_cursors_account_type_unique');
        });

        Schema::create('sync_logs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->nullable()->constrained()->cascadeOnDelete();
            $table->foreignId('connected_account_id')->nullable()->constrained()->cascadeOnDelete();
            $table->string('provider', 30)->index();
            $table->string('trigger', 20); // initial | webhook | manual | scheduled
            $table->string('status', 20)->index(); // running | success | failed
            $table->timestamp('started_at');
            $table->timestamp('finished_at')->nullable();
            $table->unsignedInteger('messages_seen')->default(0);
            $table->unsignedInteger('messages_processed')->default(0);
            $table->unsignedInteger('bookings_created')->default(0);
            $table->unsignedInteger('bookings_updated')->default(0);
            $table->string('error_code', 60)->nullable();
            $table->string('error_message', 500)->nullable(); // sanitised, never tokens/content
            $table->timestamps();
        });

        // Idempotency ledger for inbound webhooks (Pub/Sub messageId, Graph notification ids).
        Schema::create('webhook_receipts', function (Blueprint $table) {
            $table->id();
            $table->string('provider', 30);
            $table->string('receipt_key', 191);
            $table->timestamp('received_at');
            $table->unique(['provider', 'receipt_key']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('webhook_receipts');
        Schema::dropIfExists('sync_logs');
        Schema::dropIfExists('integration_sync_cursors');
        Schema::dropIfExists('integration_subscriptions');
        Schema::dropIfExists('integration_credentials');
        Schema::dropIfExists('connected_accounts');
        Schema::dropIfExists('integration_providers');
    }
};
