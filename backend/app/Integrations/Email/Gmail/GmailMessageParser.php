<?php

namespace App\Integrations\Email\Gmail;

use App\Data\NormalizedMessage;
use App\Integrations\Email\Support\AddressParser;
use App\Integrations\Email\Support\Base64Url;
use App\Integrations\Email\Support\HtmlText;
use Carbon\CarbonImmutable;
use Illuminate\Support\Str;
use Throwable;

/** Converts a Gmail `users.messages.get?format=full` resource into a NormalizedMessage. */
final class GmailMessageParser
{
    public function parse(array $message): NormalizedMessage
    {
        $payload = $message['payload'] ?? [];
        $headers = $this->headers($payload['headers'] ?? []);
        $plain = [];
        $html = [];
        $attachments = [];
        $inline = [];
        $this->walk($payload, $plain, $html, $attachments, $inline);

        [$email, $name] = AddressParser::parse($headers['from'] ?? null);
        $htmlBody = $html !== [] ? implode("\n", $html) : null;
        foreach ($inline as $contentId => $image) {
            if ($htmlBody !== null && $this->showsAsQrCode($htmlBody, $contentId)) {
                $attachments[] = $image;
            }
        }
        $text = $plain !== [] ? HtmlText::tidy(implode("\n\n", $plain)) : ($htmlBody !== null ? HtmlText::toText($htmlBody) : '');

        return new NormalizedMessage(
            provider: 'gmail',
            externalId: (string) $message['id'],
            threadId: $message['threadId'] ?? null,
            internetMessageId: isset($headers['message-id']) ? trim($headers['message-id'], '<> ') : null,
            subject: isset($headers['subject']) ? HtmlText::utf8(iconv_mime_decode($headers['subject'], ICONV_MIME_DECODE_CONTINUE_ON_ERROR, 'UTF-8') ?: $headers['subject']) : null,
            senderEmail: $email,
            senderName: $name,
            receivedAt: $this->receivedAt($message, $headers),
            textBody: $text,
            htmlBody: $htmlBody,
            attachments: $attachments,
            labels: array_values($message['labelIds'] ?? []),
        );
    }

    /** @return array<string, string> lower-cased header name => value (first occurrence) */
    private function headers(array $headers): array
    {
        $out = [];
        foreach ($headers as $h) {
            $key = strtolower((string) ($h['name'] ?? ''));
            $out[$key] ??= (string) ($h['value'] ?? '');
        }

        return $out;
    }

    private function walk(array $part, array &$plain, array &$html, array &$attachments, array &$inline): void
    {
        $mime = strtolower((string) ($part['mimeType'] ?? ''));
        $filename = (string) ($part['filename'] ?? '');
        $body = $part['body'] ?? [];

        // Inline images often carry only a Content-ID, no filename. They are kept only when
        // the mail shows them as a QR code (logos and banners are not), see parse().
        $contentId = trim($this->headers($part['headers'] ?? [])['content-id'] ?? '', '<> ');
        if ($filename === '' && $contentId !== '' && str_starts_with($mime, 'image/') && (isset($body['attachmentId']) || isset($body['data']))) {
            $inline[$contentId] = [
                'id' => (string) ($body['attachmentId'] ?? 'part:'.($part['partId'] ?? count($inline))),
                'filename' => 'qr-code-'.(preg_replace('/[^\w-]+/', '-', Str::before($contentId, '@')) ?: 'image').'.'.Str::after($mime, 'image/'),
                'mime_type' => $mime,
                'size' => (int) ($body['size'] ?? 0),
                ...(isset($body['attachmentId']) ? [] : ['data' => (string) $body['data']]),
            ];
        } elseif ($filename !== '' && (isset($body['attachmentId']) || isset($body['data']))) {
            $attachments[] = [
                'id' => (string) ($body['attachmentId'] ?? 'part:'.($part['partId'] ?? count($attachments))),
                'filename' => $filename,
                'mime_type' => $mime ?: 'application/octet-stream',
                'size' => (int) ($body['size'] ?? 0),
                // Small parts arrive inline instead of behind an attachment id.
                ...(isset($body['attachmentId']) ? [] : ['data' => (string) $body['data']]),
            ];
        } elseif (isset($body['data']) && in_array($mime, ['text/plain', 'text/html'], true)) {
            $charset = $this->charset($part['headers'] ?? []);
            $decoded = HtmlText::utf8(Base64Url::decode($body['data']), $charset);
            $mime === 'text/plain' ? $plain[] = $decoded : $html[] = $decoded;
        }

        foreach ($part['parts'] ?? [] as $child) {
            $this->walk($child, $plain, $html, $attachments, $inline);
        }
    }

    /** True when the HTML shows the inline image `cid:$contentId` with QR/barcode wording. */
    private function showsAsQrCode(string $html, string $contentId): bool
    {
        if (preg_match_all('/<img\b[^>]*>/i', $html, $tags) === false) {
            return false;
        }
        foreach ($tags[0] as $tag) {
            if (stripos($tag, 'cid:'.$contentId) !== false) {
                return preg_match('/(?<![a-z0-9])qr|bar[-_ ]?code|entry[-_ ]?pass|ticket[-_ ]?code/i', str_ireplace('cid:'.$contentId, '', $tag)) === 1
                    || preg_match('/(?<![a-z0-9])qr|bar[-_ ]?code/i', $contentId) === 1;
            }
        }

        return false;
    }

    private function charset(array $headers): ?string
    {
        $type = $this->headers($headers)['content-type'] ?? '';

        return preg_match('/charset="?([\w\-]+)"?/i', $type, $m) ? $m[1] : null;
    }

    private function receivedAt(array $message, array $headers): ?CarbonImmutable
    {
        if (isset($message['internalDate']) && is_numeric($message['internalDate'])) {
            return CarbonImmutable::createFromTimestampMs((int) $message['internalDate'], 'UTC');
        }
        try {
            return isset($headers['date']) ? CarbonImmutable::parse($headers['date'])->utc() : null;
        } catch (Throwable) {
            return null;
        }
    }
}
