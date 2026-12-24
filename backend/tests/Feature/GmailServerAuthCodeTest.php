<?php

namespace Tests\Feature;

use App\Jobs\Sync\SyncConnectedAccount;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Tests\TestCase;

class GmailServerAuthCodeTest extends TestCase
{
    use RefreshDatabase;

    private const GMAIL_SCOPE = 'openid email https://www.googleapis.com/auth/gmail.readonly';

    protected function setUp(): void
    {
        parent::setUp();
        config([
            'services.google.client_id' => 'test-google-client',
            'services.google.client_secret' => 'test-google-secret',
            'services.google.redirect' => 'https://booking.example.test/api/v1/oauth/google/callback',
            'services.google.pubsub_topic' => null,
        ]);
        Http::preventStrayRequests();
        Queue::fake();
    }

    public function test_server_auth_code_connects_gmail_and_imports_the_last_30_days(): void
    {
        $this->fakeGoogle(self::GMAIL_SCOPE);
        $user = User::factory()->create();

        $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/connected-accounts/gmail/connect-code', ['server_auth_code' => 'device-code'])
            ->assertCreated()
            ->assertJsonPath('data.provider', 'gmail')
            ->assertJsonPath('data.email', 'gmail@example.test');

        $account = $user->connectedAccounts()->sole();
        $this->assertSame('test-refresh', $account->credential->refresh_token);
        $this->assertSame('1200', $account->cursor('gmail_history_id')->cursor_value);
        Http::assertSent(fn (Request $request) => $request->url() === 'https://oauth2.googleapis.com/token'
            && $request['code'] === 'device-code'
            && $request['redirect_uri'] === ''
            && ! isset($request['code_verifier']));
        Queue::assertPushed(SyncConnectedAccount::class, fn (SyncConnectedAccount $job) => $job->accountId === $account->id);
    }

    public function test_code_without_gmail_permission_does_not_connect_a_mailbox(): void
    {
        $this->fakeGoogle('openid email');
        $user = User::factory()->create();

        $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/connected-accounts/gmail/connect-code', ['server_auth_code' => 'device-code'])
            ->assertUnprocessable()
            ->assertJsonPath('error.code', 'GMAIL_CONNECT_FAILED');

        $this->assertDatabaseCount('connected_accounts', 0);
        Queue::assertNothingPushed();
    }

    public function test_guests_cannot_connect_gmail_with_a_code(): void
    {
        $this->postJson('/api/v1/connected-accounts/gmail/connect-code', ['server_auth_code' => 'device-code'])
            ->assertUnauthorized();
    }

    private function fakeGoogle(string $scope): void
    {
        Http::fake([
            'https://oauth2.googleapis.com/token' => Http::response([
                'access_token' => 'test-access', 'refresh_token' => 'test-refresh', 'expires_in' => 3600, 'scope' => $scope,
            ]),
            'https://gmail.googleapis.com/gmail/v1/users/me/profile' => Http::response([
                'emailAddress' => 'gmail@example.test', 'historyId' => '1200',
            ]),
        ]);
    }
}
