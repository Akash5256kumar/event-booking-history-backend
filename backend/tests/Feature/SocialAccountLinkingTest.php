<?php

namespace Tests\Feature;

use App\Integrations\Identity\IdentityTokens;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

class SocialAccountLinkingTest extends TestCase
{
    use RefreshDatabase;

    public function test_google_sign_in_links_to_verified_password_account(): void
    {
        $user = User::factory()->create(['email' => 'owner@example.com', 'password' => 'secret-password']);
        $this->fakeGoogleClaims('google-sub-1', 'Owner@Example.com');

        $this->signInWithGoogle()
            ->assertOk()
            ->assertJsonPath('data.is_new_user', false);

        $user->refresh();
        $this->assertSame('google-sub-1', $user->google_id);
        $this->assertSame(1, User::query()->count());

        $this->postJson('/api/v1/auth/login', ['email' => 'owner@example.com', 'password' => 'secret-password', 'device_name' => 'test'])
            ->assertOk();
    }

    public function test_linking_an_unverified_account_revokes_its_password_and_sessions(): void
    {
        $user = User::factory()->unverified()->create(['email' => 'owner@example.com', 'password' => 'squatter-password']);
        $user->createToken('squatter');
        $this->fakeGoogleClaims('google-sub-1', 'owner@example.com');

        $this->signInWithGoogle()->assertOk();

        $user->refresh();
        $this->assertNull($user->password);
        $this->assertNotNull($user->email_verified_at);
        $this->assertSame('google-sub-1', $user->google_id);
        $this->assertSame(1, $user->tokens()->count());

        $this->postJson('/api/v1/auth/login', ['email' => 'owner@example.com', 'password' => 'squatter-password', 'device_name' => 'test'])
            ->assertUnauthorized();
    }

    public function test_email_linked_to_another_google_identity_is_rejected(): void
    {
        User::factory()->create(['email' => 'owner@example.com', 'google_id' => 'google-sub-original']);
        $this->fakeGoogleClaims('google-sub-other', 'owner@example.com');

        $this->signInWithGoogle()->assertStatus(409);
    }

    public function test_unverified_provider_email_is_not_linked(): void
    {
        $user = User::factory()->create(['email' => 'owner@example.com']);
        $this->fakeGoogleClaims('google-sub-1', 'owner@example.com', emailVerified: false);

        $this->signInWithGoogle()->assertUnauthorized();
        $this->assertNull($user->refresh()->google_id);
    }

    private function fakeGoogleClaims(string $subject, string $email, bool $emailVerified = true): void
    {
        $this->mock(IdentityTokens::class)
            ->shouldReceive('verify')
            ->andReturn(['sub' => $subject, 'email' => $email, 'email_verified' => $emailVerified, 'name' => 'Owner']);
    }

    private function signInWithGoogle(): TestResponse
    {
        return $this->postJson('/api/v1/auth/social/google', ['id_token' => 'fake-token', 'device_name' => 'test']);
    }
}
