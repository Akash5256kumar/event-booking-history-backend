<?php

namespace Tests\Feature;

use App\Data\EmailHistoryRange;
use App\Enums\AccountStatus;
use App\Integrations\Email\EmailProviderManager;
use App\Integrations\Email\Exceptions\ReauthRequiredException;
use App\Models\ConnectedAccount;
use App\Models\User;
use App\Services\Accounts\ConnectedAccountRegistrar;
use Carbon\CarbonImmutable;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class ZohoMailTest extends TestCase
{
    use RefreshDatabase;

    private const MAIL = 'https://mail.zoho.in/api/accounts/9001';

    protected function setUp(): void
    {
        parent::setUp();
        config([
            'services.zoho.client_id' => 'test-zoho-client',
            'services.zoho.client_secret' => 'test-zoho-secret',
            'services.zoho.redirect' => 'https://booking.example.test/api/v1/oauth/zoho/callback',
        ]);
        Http::preventStrayRequests();
    }

    public function test_zoho_connect_asks_for_offline_read_only_access(): void
    {
        $user = User::factory()->create();

        $url = $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/connected-accounts/zoho/connect')
            ->assertOk()
            ->json('data.authorization_url');

        $this->assertStringStartsWith('https://accounts.zoho.com/oauth/v2/auth?', $url);
        parse_str((string) parse_url($url, PHP_URL_QUERY), $query);
        $this->assertSame('ZohoMail.accounts.READ,ZohoMail.folders.READ,ZohoMail.messages.READ', $query['scope']);
        $this->assertSame('offline', $query['access_type']);
        $this->assertSame('consent', $query['prompt']);
        $this->assertArrayNotHasKey('code_challenge', $query);
        $this->assertStringNotContainsString('test-zoho-secret', $url);
    }

    public function test_callback_uses_the_data_centre_zoho_reports_and_saves_the_inbox(): void
    {
        Http::fake([
            'https://accounts.zoho.in/oauth/v2/token' => Http::response([
                'access_token' => 'zoho-access', 'refresh_token' => 'zoho-refresh', 'expires_in' => 3600,
                'api_domain' => 'https://www.zohoapis.in', 'token_type' => 'Bearer',
            ]),
            'https://mail.zoho.in/api/accounts' => Http::response(['data' => [[
                'accountId' => '9001', 'primaryEmailAddress' => 'Person@Example.in', 'displayName' => 'Person',
            ]]]),
            self::MAIL.'/folders' => Http::response(['data' => [
                ['folderId' => '11', 'folderName' => 'Sent', 'folderType' => 'Sent'],
                ['folderId' => '10', 'folderName' => 'Inbox', 'folderType' => 'Inbox'],
            ]]),
            // The first incremental sync runs right after connecting; nothing new yet.
            self::MAIL.'/messages/view*' => Http::response(['data' => []]),
        ]);
        $user = User::factory()->create();
        $state = $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/connected-accounts/zoho/connect')->json('data.state');

        $this->get('/api/v1/oauth/zoho/callback?'.http_build_query([
            'code' => 'zoho-code', 'state' => $state, 'location' => 'in', 'accounts-server' => 'https://accounts.zoho.in',
        ]))->assertRedirectContains('status=success')->assertRedirectContains('provider=zoho');

        $account = $user->connectedAccounts()->sole();
        $this->assertSame('zoho', $account->provider);
        $this->assertSame('person@example.in', $account->email);
        $this->assertSame('9001', $account->external_account_id);
        $this->assertSame(['accounts_server' => 'https://accounts.zoho.in', 'inbox_folder_id' => '10'], $account->provider_metadata);
        $this->assertSame('zoho-refresh', $account->credential->refresh_token);
        $this->assertNotNull($account->cursor('zoho_received_time'));
        $this->assertNotNull($account->cursor_established_at);
        $this->assertNotNull($account->last_synced_at);
        Http::assertSent(fn (Request $request) => $request->url() === 'https://accounts.zoho.in/oauth/v2/token'
            && $request['code'] === 'zoho-code'
            && ! isset($request['code_verifier']));
        Http::assertSent(fn (Request $request) => $request->url() === 'https://mail.zoho.in/api/accounts'
            && $request->header('Authorization') === ['Zoho-oauthtoken zoho-access']);
    }

    public function test_callback_refuses_an_unknown_data_centre_without_sending_the_secret(): void
    {
        Http::fake();
        $user = User::factory()->create();
        $state = $this->withToken($user->createToken('Owner')->plainTextToken)
            ->postJson('/api/v1/connected-accounts/zoho/connect')->json('data.state');

        $this->get('/api/v1/oauth/zoho/callback?'.http_build_query([
            'code' => 'zoho-code', 'state' => $state, 'accounts-server' => 'https://accounts.zoho.in.attacker.test',
        ]))->assertRedirectContains('error=invalid_data_center');

        Http::assertNothingSent();
        $this->assertDatabaseCount('connected_accounts', 0);
    }

    public function test_new_mail_is_found_after_the_cursor_and_history_stops_at_the_range_start(): void
    {
        $account = $this->zohoAccount();
        $account->storeCursor('zoho_received_time', '2000', now());
        Http::fake([
            self::MAIL.'/messages/view*' => Http::sequence()
                ->push(['data' => [
                    ['messageId' => 'new-2', 'receivedTime' => '4000'],
                    ['messageId' => 'new-1', 'receivedTime' => '3000'],
                    ['messageId' => 'old', 'receivedTime' => '2000'],
                ]])
                ->push(['data' => [
                    ['messageId' => 'after-range', 'receivedTime' => (string) CarbonImmutable::parse('2026-11-16T00:00:00Z')->getTimestampMs()],
                    ['messageId' => 'in-range', 'receivedTime' => (string) CarbonImmutable::parse('2026-11-15T10:00:00Z')->getTimestampMs()],
                    ['messageId' => 'before-range', 'receivedTime' => (string) CarbonImmutable::parse('2026-11-14T00:00:00Z')->getTimestampMs()],
                ]]),
        ]);
        $zoho = app(EmailProviderManager::class)->forAccount($account);

        $changes = $zoho->fetchChanges($account);
        $this->assertSame(['new-2', 'new-1'], $changes['message_ids']);
        $this->assertSame('4000', $changes['cursor']);
        $this->assertFalse($changes['cursor_reset']);

        $range = new EmailHistoryRange(CarbonImmutable::parse('2026-11-14T18:30:00Z'), CarbonImmutable::parse('2026-11-15T18:30:00Z'));
        $this->assertSame(['in-range'], iterator_to_array($zoho->fetchHistory($account, $range), false));

        Http::assertSent(function (Request $request) {
            parse_str((string) parse_url($request->url(), PHP_URL_QUERY), $query);

            return ($query['folderId'] ?? null) === '10' && ($query['sortorder'] ?? null) === 'false' && ($query['start'] ?? null) === '1';
        });
    }

    public function test_message_is_normalised_with_its_pdf_ticket(): void
    {
        $account = $this->zohoAccount();
        $message = self::MAIL.'/folders/10/messages/77';
        Http::fake([
            $message.'/details' => Http::response(['data' => [
                'messageId' => '77', 'threadId' => '70', 'subject' => 'Your booking &amp; ticket',
                'fromAddress' => 'Air India &lt;tickets@airindia.example&gt;', 'sender' => 'Air India',
                'receivedTime' => '1765000000000', 'hasAttachment' => '1',
            ]]),
            $message.'/content' => Http::response(['data' => ['content' => '<p>PNR <b>ABC123</b></p>']]),
            $message.'/attachmentinfo' => Http::response(['data' => ['attachments' => [
                ['attachmentId' => 'a1', 'attachmentName' => 'ticket.PDF', 'attachmentSize' => 4],
                ['attachmentId' => 'a2', 'attachmentName' => 'archive.zip', 'attachmentSize' => 4],
            ]]]),
            $message.'/attachments/a1' => Http::response('%PDF', 200, ['Content-Type' => 'application/pdf']),
        ]);
        $zoho = app(EmailProviderManager::class)->forAccount($account);

        $normalized = $zoho->fetchMessage($account, '77');
        $this->assertSame('zoho', $normalized->provider);
        $this->assertSame('Your booking & ticket', $normalized->subject);
        $this->assertSame('tickets@airindia.example', $normalized->senderEmail);
        $this->assertStringContainsString('ABC123', $normalized->textBody);
        $this->assertSame('2025-12-06T05:46:40+00:00', $normalized->receivedAt->toIso8601String());
        $this->assertSame('application/pdf', $normalized->attachments[0]['mime_type']);

        $files = $zoho->fetchAttachments($account, '77');
        $this->assertCount(1, $files);
        $this->assertSame(['filename' => 'ticket.PDF', 'mime_type' => 'application/pdf', 'size' => 4, 'content' => '%PDF'], $files[0]);
    }

    public function test_tokens_refresh_in_the_saved_data_centre_and_a_revoked_token_asks_to_reconnect(): void
    {
        $account = $this->zohoAccount();
        Http::fake([
            'https://accounts.zoho.in/oauth/v2/token' => Http::sequence()
                ->push(['access_token' => 'fresh-access', 'expires_in' => 3600])
                ->push(['error' => 'invalid_code']),
        ]);
        $zoho = app(EmailProviderManager::class)->forAccount($account);

        $this->assertSame('fresh-access', $zoho->refreshToken($account)['access_token']);
        $this->assertSame('zoho-refresh', $account->credential->refresh()->refresh_token);

        try {
            $zoho->refreshToken($account);
            $this->fail('A revoked Zoho token should ask the person to reconnect.');
        } catch (ReauthRequiredException) {
            $this->assertSame(AccountStatus::ReauthRequired, $account->refresh()->status);
        }
    }

    private function zohoAccount(): ConnectedAccount
    {
        $user = User::factory()->create();

        return app(ConnectedAccountRegistrar::class)->register($user->id, 'zoho', [
            'external_id' => '9001',
            'email' => 'person@example.in',
            'display_name' => 'Person',
            'metadata' => ['accounts_server' => 'https://accounts.zoho.in', 'inbox_folder_id' => '10'],
        ], ['access_token' => 'zoho-access', 'refresh_token' => 'zoho-refresh']);
    }
}
