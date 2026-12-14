<?php

namespace App\Integrations\Email\Gmail;

use App\Data\NormalizedMessage;
use App\Integrations\Email\Support\AddressParser;
use App\Integrations\Email\Support\Base64Url;
use App\Integrations\Email\Support\HtmlText;
use Carbon\CarbonImmutable;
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
        $this->walk($payload, $plain, $html, $attachments);

        [$email, $name] = AddressParser::parse($headers['from'] ?? null);
        $htmlBody = $html !== [] ? implode("\n", $html) : null;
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

    private function walk(array $part, array &$plain, array &$html, array &$attachments): void
    {
        $mime = strtolower((string) ($part['mimeType'] ?? ''));
        $filename = (string) ($part['filename'] ?? '');
        $body = $part['body'] ?? [];

        if ($filename !== '' && (isset($body['attachmentId']) || isset($body['data']))) {
            $attachments[] = [
                'id' => (string) ($body['attachmentId'] ?? 'part:'.($part['partId'] ?? count($attachments))),
                'filename' => $filename,
                'mime_type' => $mime ?: 'application/octet-stream',
                'size' => (int) ($body['size'] ?? 0),
            ];
        } elseif (isset($body['data']) && in_array($mime, ['text/plain', 'text/html'], true)) {
            $charset = $this->charset($part['headers'] ?? []);
            $decoded = HtmlText::utf8(Base64Url::decode($body['data']), $charset);
            $mime === 'text/plain' ? $plain[] = $decoded : $html[] = $decoded;
        }

        foreach ($part['parts'] ?? [] as $child) {
            $this->walk($child, $plain, $html, $attachments);
        }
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
