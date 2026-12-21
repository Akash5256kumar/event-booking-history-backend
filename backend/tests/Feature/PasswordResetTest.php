<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class PasswordResetTest extends TestCase
{
    use RefreshDatabase;

    public function test_social_only_user_can_set_a_password_with_an_email_code(): void
    {
        $user = User::factory()->create(['password' => null, 'google_id' => 'google-sub-1']);
        $staleToken = $user->createToken('Old device')->plainTextToken;

        $this->postJson('/api/v1/auth/forgot-password', ['email' => $user->email])->assertOk();
        $this->postJson('/api/v1/auth/reset-password', [
            'email' => $user->email,
            'code' => $this->lastMailCode(),
            'password' => 'brand-new-password',
            'password_confirmation' => 'brand-new-password',
        ])->assertOk();

        $this->postJson('/api/v1/auth/login', ['email' => $user->email, 'password' => 'brand-new-password', 'device_name' => 'Test'])
            ->assertOk()->assertJsonPath('data.user.id', $user->id);
        $this->assertSame('google-sub-1', $user->fresh()->google_id);
        $this->app['auth']->forgetGuards();
        $this->withToken($staleToken)->getJson('/api/v1/auth/me')->assertUnauthorized();
    }

    public function test_reset_marks_an_unverified_email_as_verified(): void
    {
        $user = User::factory()->unverified()->create(['password' => 'original-password']);

        $this->postJson('/api/v1/auth/forgot-password', ['email' => $user->email])->assertOk();
        $this->postJson('/api/v1/auth/reset-password', [
            'email' => $user->email,
            'code' => $this->lastMailCode(),
            'password' => 'brand-new-password',
            'password_confirmation' => 'brand-new-password',
        ])->assertOk();

        $this->assertNotNull($user->fresh()->email_verified_at);
    }

    public function test_unknown_email_gets_a_generic_response_and_no_mail(): void
    {
        $this->postJson('/api/v1/auth/forgot-password', ['email' => 'nobody@example.com'])->assertOk();

        $this->assertCount(0, Mail::mailer()->getSymfonyTransport()->messages());
        $this->postJson('/api/v1/auth/reset-password', [
            'email' => 'nobody@example.com',
            'code' => '123456',
            'password' => 'brand-new-password',
            'password_confirmation' => 'brand-new-password',
        ])->assertGone()->assertJsonPath('error.code', 'CODE_EXPIRED');
    }

    private function lastMailCode(): string
    {
        $message = Mail::mailer()->getSymfonyTransport()->messages()->last()->getOriginalMessage();
        $this->assertMatchesRegularExpression('/\b[0-9]{6}\b/', $message->getTextBody());
        preg_match('/\b[0-9]{6}\b/', $message->getTextBody(), $matches);

        return $matches[0];
    }
}
