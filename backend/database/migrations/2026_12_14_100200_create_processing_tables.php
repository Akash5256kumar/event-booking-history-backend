<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // Email-specific metadata, one row per provider message.
        Schema::create('source_messages', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('connected_account_id')->constrained()->cascadeOnDelete();
            $table->string('provider', 30);
            $table->string('external_message_id', 191);
            $table->string('thread_id', 191)->nullable();
            $table->string('internet_message_id', 191)->nullable()->index();
            $table->text('subject')->nullable(); // encrypted cast
            $table->string('sender_email')->nullable();
            $table->string('sender_name')->nullable();
            $table->timestamp('received_at')->nullable();
            $table->string('status', 20)->default('pending')->index(); // pending | processing | processed | ignored | failed
            $table->string('ignore_reason', 60)->nullable();
            $table->timestamp('processed_at')->nullable();
            $table->timestamps();
            // Idempotency: the same provider message is stored once per account.
            $table->unique(['connected_account_id', 'external_message_id']);
        });

        // Provider-neutral evidence item processed by the extraction pipeline.
        Schema::create('source_records', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('source_type', 20); // gmail | outlook | document | manual
            $table->foreignId('source_message_id')->nullable()->constrained()->nullOnDelete();
            $table->unsignedBigInteger('booking_document_id')->nullable()->index();
            $table->char('content_hash', 64)->nullable(); // sha256 of normalised content
            $table->timestamp('source_timestamp')->nullable(); // when the source says it was sent
            $table->string('status', 20)->default('pending')->index();
            $table->timestamps();
            $table->index(['user_id', 'content_hash']);
        });

        // Raw content kept only for the retention window (RAW_CONTENT_RETENTION_DAYS).
        Schema::create('raw_ingestion_records', function (Blueprint $table) {
            $table->id();
            $table->foreignId('source_record_id')->unique()->constrained()->cascadeOnDelete();
            $table->string('content_type', 60)->default('text/plain');
            $table->longText('body')->nullable(); // encrypted cast; nulled when purged
            $table->json('attachments_meta')->nullable();
            $table->timestamp('expires_at')->index();
            $table->timestamp('purged_at')->nullable();
            $table->timestamps();
        });

        Schema::create('extracted_data', function (Blueprint $table) {
            $table->id();
            $table->foreignId('source_record_id')->constrained()->cascadeOnDelete();
            $table->unsignedBigInteger('booking_id')->nullable()->index();
            $table->string('ai_provider', 30);
            $table->string('model', 60)->nullable();
            $table->string('prompt_version', 20)->nullable();
            $table->string('classification', 40)->index();
            $table->boolean('is_booking')->default(false);
            $table->decimal('confidence', 4, 3)->default(0);
            $table->json('payload')->nullable(); // validated structured output only
            $table->json('missing_fields')->nullable();
            $table->json('validation_errors')->nullable();
            $table->string('status', 20)->index(); // valid | needs_review | low_confidence | invalid | failed
            $table->unsignedInteger('input_tokens')->nullable();
            $table->unsignedInteger('output_tokens')->nullable();
            $table->timestamps();
        });

        Schema::create('processing_jobs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->nullable()->constrained()->cascadeOnDelete();
            $table->foreignId('source_record_id')->nullable()->constrained()->cascadeOnDelete();
            $table->string('job_type', 60)->index();
            $table->string('idempotency_key', 191)->unique();
            $table->string('status', 20)->default('queued')->index(); // queued | running | succeeded | failed
            $table->unsignedSmallInteger('attempts')->default(0);
            $table->string('last_error', 500)->nullable();
            $table->timestamp('started_at')->nullable();
            $table->timestamp('finished_at')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('processing_jobs');
        Schema::dropIfExists('extracted_data');
        Schema::dropIfExists('raw_ingestion_records');
        Schema::dropIfExists('source_records');
        Schema::dropIfExists('source_messages');
    }
};
