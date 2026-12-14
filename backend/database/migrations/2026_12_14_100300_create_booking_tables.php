<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('bookings', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->string('title');
            $table->string('category', 30)->index();
            $table->string('subcategory', 30)->nullable()->index();
            $table->string('provider', 160)->nullable();
            // Normalised keys used by exact-match deduplication (lowercase, no spaces/punctuation).
            $table->string('provider_key', 160)->nullable();
            $table->string('booking_reference', 120)->nullable();
            $table->string('reference_key', 120)->nullable();
            $table->date('booking_date')->nullable();
            $table->timestamp('start_datetime')->nullable()->index();
            $table->timestamp('end_datetime')->nullable()->index();
            $table->string('timezone', 64)->default('Asia/Kolkata');
            $table->string('location')->nullable();
            $table->string('destination')->nullable();
            $table->string('venue')->nullable();
            $table->string('address', 500)->nullable();
            $table->decimal('price', 12, 2)->nullable();
            $table->char('currency', 3)->nullable();
            $table->string('payment_status', 30)->default('unknown');
            $table->string('booking_status', 30)->default('detected')->index();
            $table->string('ticket_url', 1000)->nullable();
            $table->string('provider_url', 1000)->nullable();
            $table->decimal('confidence_score', 4, 3)->nullable();
            $table->boolean('needs_verification')->default(false)->index();
            $table->timestamp('verified_at')->nullable();
            $table->json('metadata')->nullable();
            $table->timestamp('status_changed_at')->nullable();
            $table->timestamps();
            $table->softDeletes();
            $table->index(['user_id', 'provider_key', 'reference_key']);
            $table->index(['user_id', 'booking_status', 'start_datetime']);
        });

        Schema::create('booking_documents', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained()->cascadeOnDelete();
            $table->foreignId('booking_id')->nullable()->constrained()->nullOnDelete();
            $table->string('disk', 30);
            $table->string('path', 500);
            $table->string('original_name');
            $table->string('mime_type', 100);
            $table->unsignedBigInteger('size_bytes');
            $table->char('sha256', 64);
            $table->string('document_type', 30)->default('other');
            $table->string('processing_status', 20)->default('uploaded')->index();
            $table->string('processing_error', 500)->nullable();
            $table->timestamps();
            $table->softDeletes();
            $table->index(['user_id', 'sha256']);
        });

        Schema::create('booking_sources', function (Blueprint $table) {
            $table->id();
            $table->foreignId('booking_id')->constrained()->cascadeOnDelete();
            $table->foreignId('source_record_id')->constrained()->cascadeOnDelete();
            $table->foreignId('extracted_data_id')->nullable()->constrained('extracted_data')->nullOnDelete();
            $table->string('relation', 20); // created | updated | cancelled | duplicate | document | confirmed
            $table->timestamp('received_at')->nullable();
            $table->timestamps();
            $table->unique(['booking_id', 'source_record_id']);
        });

        Schema::create('booking_status_history', function (Blueprint $table) {
            $table->id();
            $table->foreignId('booking_id')->constrained()->cascadeOnDelete();
            $table->string('from_status', 30)->nullable();
            $table->string('to_status', 30);
            $table->string('changed_by', 20)->default('system'); // system | user | admin
            $table->string('reason', 500)->nullable();
            $table->json('changes')->nullable(); // field => {old, new}
            $table->foreignId('source_record_id')->nullable()->constrained()->nullOnDelete();
            $table->timestamp('created_at')->nullable();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('booking_status_history');
        Schema::dropIfExists('booking_sources');
        Schema::dropIfExists('booking_documents');
        Schema::dropIfExists('bookings');
    }
};
