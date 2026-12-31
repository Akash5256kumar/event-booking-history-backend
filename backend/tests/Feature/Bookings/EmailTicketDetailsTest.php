<?php

namespace Tests\Feature\Bookings;

use App\Integrations\Email\Gmail\GmailMessageParser;
use App\Integrations\Email\Support\Base64Url;
use App\Models\ConnectedAccount;
use App\Services\Extraction\BookingDataValidator;
use App\Services\Extraction\ExtractionSchema;
use App\Services\Ingestion\EmailQrImageCollector;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class EmailTicketDetailsTest extends TestCase
{
    use RefreshDatabase;

    public function test_a_train_email_keeps_seats_key_facts_and_its_ticket_files(): void
    {
        $inbox = sys_get_temp_dir().'/ticket-details-'.Str::uuid();
        config([
            'integrations.sandbox' => true,
            'integrations.sandbox_inbox_path' => $inbox,
            'services.google.client_id' => null,
            'booking.ai.provider' => 'openai',
            'booking.ai.openai.api_key' => 'fake-openai-key',
            'booking.documents.disk' => 'local_private',
        ]);
        Storage::fake('local_private');
        $departure = now()->addDays(6)->setTime(16, 55);
        Http::preventStrayRequests();
        Http::fake(['https://api.openai.com/v1/responses' => Http::response($this->openAiAnswer($departure->toIso8601String()))]);

        try {
            $token = $this->postJson('/api/v1/auth/register', [
                'name' => 'Asha Rao', 'email' => 'asha@example.test', 'password' => 'test-password',
                'password_confirmation' => 'test-password', 'device_name' => 'Feature test',
            ])->assertCreated()->json('data.token');
            $this->withToken($token)->postJson('/api/v1/connected-accounts/gmail/connect')->assertOk();
            $account = ConnectedAccount::query()->sole();

            $pdf = "%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF";
            $qr = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
            File::ensureDirectoryExists("{$inbox}/{$account->id}");
            File::put("{$inbox}/{$account->id}/irctc.json", json_encode([
                'from' => 'IRCTC <ticketadmin@irctc.example>',
                'subject' => 'Booking Confirmation on IRCTC, Train: 12952',
                'text' => 'Your e-ticket is attached. PNR 4521897365.',
                'received_at' => now()->toISOString(),
                'attachments' => [
                    ['filename' => 'eticket_4521897365.pdf', 'mime_type' => 'application/pdf', 'content_base64' => base64_encode($pdf)],
                    ['filename' => 'qr-code.png', 'mime_type' => 'image/png', 'content_base64' => base64_encode($qr)],
                    // The same file twice in one email is stored once.
                    ['filename' => 'copy.pdf', 'mime_type' => 'application/pdf', 'content_base64' => base64_encode($pdf)],
                ],
            ]));

            $this->postJson("/api/v1/connected-accounts/{$account->id}/sync")->assertAccepted();

            $booking = $this->getJson('/api/v1/bookings')->assertOk()->json('data.0');
            $this->assertSame('4521897365', $booking['booking_reference']);
            $this->assertSame('3A', $booking['travel_class']);
            $this->assertSame([
                ['name' => 'Asha Rao', 'age' => '34', 'gender' => 'F', 'coach' => 'B2', 'seat' => '35', 'berth' => 'Lower', 'status' => 'CNF'],
            ], $booking['passenger_details']);
            $this->assertContains(['label' => 'Train', 'value' => '12952 Mumbai Rajdhani'], $booking['details']);
            $this->assertContains(['label' => 'Boarding station', 'value' => 'New Delhi (NDLS)'], $booking['details']);
            $this->assertCount(2, $booking['details']);

            $documents = $this->getJson("/api/v1/bookings/{$booking['id']}/documents")->assertOk()->json('data');
            $this->assertCount(2, $documents);
            $this->assertEqualsCanonicalizing(['eticket_4521897365.pdf', 'qr-code.png'], array_column($documents, 'original_name'));
            $this->assertSame('ticket', collect($documents)->firstWhere('original_name', 'qr-code.png')['document_type']);
            $this->assertNotEmpty($documents[0]['download_url']);
        } finally {
            File::deleteDirectory($inbox);
        }
    }

    public function test_a_qr_code_shown_inside_the_email_is_kept_with_the_booking(): void
    {
        $inbox = sys_get_temp_dir().'/ticket-qr-'.Str::uuid();
        config([
            'integrations.sandbox' => true,
            'integrations.sandbox_inbox_path' => $inbox,
            'services.google.client_id' => null,
            'booking.ai.provider' => 'openai',
            'booking.ai.openai.api_key' => 'fake-openai-key',
            'booking.documents.disk' => 'local_private',
        ]);
        Storage::fake('local_private');
        // Organiser hosts are public; the internal one must never be fetched.
        $this->app->instance(EmailQrImageCollector::class, new EmailQrImageCollector(
            fn (string $host): array => $host === 'intranet.example' ? ['10.0.0.5'] : ['93.184.216.34'],
        ));
        $png = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
        $embedded = $png.'embedded';
        Http::preventStrayRequests();
        Http::fake([
            'https://api.openai.com/v1/responses' => Http::response($this->openAiAnswer(now()->addDays(6)->toIso8601String())),
            'https://tickets.example/passes/8842.png' => Http::response($png, 200, ['Content-Type' => 'image/png']),
        ]);

        try {
            $token = $this->postJson('/api/v1/auth/register', [
                'name' => 'Asha Rao', 'email' => 'asha@example.test', 'password' => 'test-password',
                'password_confirmation' => 'test-password', 'device_name' => 'Feature test',
            ])->assertCreated()->json('data.token');
            $this->withToken($token)->postJson('/api/v1/connected-accounts/gmail/connect')->assertOk();
            $account = ConnectedAccount::query()->sole();

            File::ensureDirectoryExists("{$inbox}/{$account->id}");
            File::put("{$inbox}/{$account->id}/mixer.json", json_encode([
                'from' => 'Events <tickets@events.example>',
                'subject' => 'Your ticket: New Year Founders & Tech Mixer 2027',
                'html' => '<p>Show this at the entry. Booking TKT-2027-0101-8842</p>'
                    .'<img src="https://cdn.events.example/logo.png" alt="Events logo" width="120">'
                    .'<img src="https://tickets.example/passes/8842.png" alt="Your entry QR code" width="220">'
                    .'<img src="data:image/png;base64,'.base64_encode($embedded).'" class="ticket-qr">'
                    .'<img src="https://intranet.example/qr.png" alt="QR">'
                    .'<img src="https://tracker.example/open/qr.gif" width="1" height="1">',
                'received_at' => now()->toISOString(),
            ]));

            $this->postJson("/api/v1/connected-accounts/{$account->id}/sync")->assertAccepted();

            $booking = $this->getJson('/api/v1/bookings')->assertOk()->json('data.0');
            $documents = $this->getJson("/api/v1/bookings/{$booking['id']}/documents")->assertOk()->json('data');
            $this->assertEqualsCanonicalizing(['qr-code.png', 'qr-code-2.png'], array_column($documents, 'original_name'));
            $this->assertSame(['ticket', 'ticket'], array_column($documents, 'document_type'));
            Http::assertNotSent(fn ($request) => str_contains($request->url(), 'logo.png') || str_contains($request->url(), 'intranet') || str_contains($request->url(), 'tracker'));
        } finally {
            File::deleteDirectory($inbox);
        }
    }

    public function test_gmail_keeps_an_inline_qr_image_but_not_the_inline_logo(): void
    {
        $b64 = fn (string $value): string => rtrim(strtr(base64_encode($value), '+/', '-_'), '=');
        $html = '<img src="cid:logo@mail"><p>Entry pass</p><img src="cid:img002@mail" alt="Scan this QR at the gate">';
        $message = (new GmailMessageParser)->parse([
            'id' => 'm1',
            'payload' => ['mimeType' => 'multipart/related', 'headers' => [['name' => 'Subject', 'value' => 'Your ticket']], 'parts' => [
                ['partId' => '0', 'mimeType' => 'text/html', 'body' => ['data' => $b64($html)]],
                ['partId' => '1', 'mimeType' => 'image/png', 'filename' => '', 'headers' => [['name' => 'Content-ID', 'value' => '<logo@mail>']], 'body' => ['attachmentId' => 'att-logo', 'size' => 900]],
                ['partId' => '2', 'mimeType' => 'image/png', 'filename' => '', 'headers' => [['name' => 'Content-ID', 'value' => '<img002@mail>']], 'body' => ['data' => $b64('qr-bytes'), 'size' => 8]],
            ]],
        ]);

        $this->assertCount(1, $message->attachments);
        $this->assertSame('qr-code-img002.png', $message->attachments[0]['filename']);
        $this->assertSame('part:2', $message->attachments[0]['id']);
        $this->assertSame('qr-bytes', Base64Url::decode($message->attachments[0]['data']));
    }

    public function test_follow_up_details_update_by_label_without_dropping_others(): void
    {
        $service = app(BookingDataValidator::class);
        $clean = $service->validate([
            ...ExtractionSchema::emptyBooking(),
            'title' => 'Delhi → Mumbai train', 'category' => 'travel', 'booking_reference' => 'PNR1',
            'details' => [
                ['label' => 'Gate', 'value' => '  <b>4</b> '],
                ['label' => 'gate', 'value' => 'duplicate'],
                ['label' => '', 'value' => 'no label'],
                'not an item',
            ],
            'passenger_details' => [['name' => null, 'age' => null, 'gender' => null, 'coach' => null, 'seat' => null, 'berth' => null, 'status' => null]],
        ], 'Asia/Kolkata');

        $this->assertSame([['label' => 'Gate', 'value' => '4']], $clean['data']['details']);
        $this->assertSame([], $clean['data']['passenger_details']);
    }

    /** @return array<string, mixed> */
    private function openAiAnswer(string $departure): array
    {
        return [
            'status' => 'completed',
            'output' => [['type' => 'message', 'content' => [['type' => 'output_text', 'text' => json_encode([
                'classification' => 'train_reservation',
                'is_booking' => true,
                'booking' => [
                    ...ExtractionSchema::emptyBooking(),
                    'title' => 'New Delhi → Mumbai Central train',
                    'category' => 'travel',
                    'subcategory' => 'train',
                    'provider' => 'IRCTC',
                    'booking_reference' => '4521897365',
                    'start_datetime' => $departure,
                    'timezone' => 'Asia/Kolkata',
                    'location' => 'New Delhi',
                    'destination' => 'Mumbai Central',
                    'travel_class' => '3A',
                    'passengers' => ['Asha Rao'],
                    'passenger_details' => [
                        ['name' => 'Asha Rao', 'age' => '34', 'gender' => 'F', 'coach' => 'B2', 'seat' => '35', 'berth' => 'Lower', 'status' => 'CNF'],
                    ],
                    'details' => [
                        ['label' => 'Train', 'value' => '12952 Mumbai Rajdhani'],
                        ['label' => 'Boarding station', 'value' => 'New Delhi (NDLS)'],
                    ],
                ],
                'confidence' => 0.96,
                'missing_fields' => [],
                'is_forwarded' => false,
                'original_sent_at' => null,
            ], JSON_THROW_ON_ERROR)]]]],
        ];
    }
}
