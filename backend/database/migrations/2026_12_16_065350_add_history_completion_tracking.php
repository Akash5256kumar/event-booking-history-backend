<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        Schema::table('sync_logs', function (Blueprint $table) {
            $table->unsignedInteger('messages_checked')->default(0);
            $table->timestamp('completed_at')->nullable();
        });

        Schema::table('source_records', function (Blueprint $table) {
            $table->foreignId('sync_log_id')->nullable()->constrained()->nullOnDelete();
        });

        // Earlier runs are treated as done so they never show as still processing.
        DB::table('sync_logs')->whereNull('completed_at')->whereNotNull('finished_at')
            ->update(['completed_at' => DB::raw('finished_at')]);
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('source_records', function (Blueprint $table) {
            $table->dropConstrainedForeignId('sync_log_id');
        });

        Schema::table('sync_logs', function (Blueprint $table) {
            $table->dropColumn(['messages_checked', 'completed_at']);
        });
    }
};
