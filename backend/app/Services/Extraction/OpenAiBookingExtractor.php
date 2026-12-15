<?php

namespace App\Services\Extraction;

use App\Contracts\BookingExtractionInterface;
use App\Services\Extraction\Exceptions\ExtractionFailedException;
use App\Services\Extraction\Exceptions\RetryableExtractionException;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Support\Facades\Http;

final class OpenAiBookingExtractor implements BookingExtractionInterface, SupportsBinaryAttachments
{
    private const ENDPOINT = 'https://api.openai.com/v1/responses';

    private const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/gif', 'image/webp'];

    public function __construct(
        private readonly PromptBuilder $prompts,
        private readonly BookingDataValidator $validator,
    ) {}

    public function classify(array $input): array
    {
        $result = $this->extract($input);

        return ['classification' => $result['classification'], 'is_booking' => $result['is_booking'], 'confidence' => $result['confidence']];
    }

    public function extract(array $input): array
    {
        $model = (string) config('booking.ai.openai.model');
        $key = config('booking.ai.openai.api_key');
        if (blank($key)) {
            throw new RetryableExtractionException('OpenAI API key is not configured.');
        }

        try {
            $response = Http::withToken($key)
                ->acceptJson()
                ->withoutRedirecting()
                ->connectTimeout(10)
                ->timeout((int) config('booking.ai.timeout'))
                ->post(self::ENDPOINT, [
                    'model' => $model,
                    'instructions' => PromptBuilder::SYSTEM_PROMPT,
                    'input' => [['role' => 'user', 'content' => $this->content($input)]],
                    'store' => false,
                    'max_output_tokens' => 8000,
                    'text' => ['format' => [
                        'type' => 'json_schema',
                        'name' => 'booking_extraction',
                        'strict' => true,
                        'schema' => ExtractionSchema::jsonSchema(),
                    ]],
                ]);
        } catch (ConnectionException) {
            throw new RetryableExtractionException('OpenAI provider could not be reached.');
        }

        if ($response->serverError() || in_array($response->status(), [408, 429], true)) {
            throw new RetryableExtractionException('OpenAI provider is temporarily unavailable (HTTP '.$response->status().').');
        }
        if (in_array($response->status(), [401, 403], true)) {
            throw new RetryableExtractionException('OpenAI rejected the API key or project permissions.');
        }
        if (! $response->successful()) {
            throw new ExtractionFailedException('openai_http_'.$response->status(), $model);
        }

        return $this->parseResponse($response->json() ?? [], $model);
    }

    public function validate(array $data): array
    {
        return $this->validator->validate($data, $data['_fallback_timezone'] ?? null);
    }

    private function content(array $input): array
    {
        $content = [['type' => 'input_text', 'text' => $this->prompts->userText($input)]];
        foreach ($input['attachments'] ?? [] as $attachment) {
            $base64 = $attachment['content_base64'] ?? null;
            if (! is_string($base64) || blank($base64)) {
                continue;
            }
            $mime = strtolower((string) ($attachment['mime_type'] ?? ''));
            $mime = $mime === 'image/jpg' ? 'image/jpeg' : $mime;
            $dataUrl = 'data:'.$mime.';base64,'.preg_replace('/\s+/', '', $base64);

            if ($mime === 'application/pdf') {
                $content[] = ['type' => 'input_file', 'filename' => 'booking.pdf', 'file_data' => $dataUrl];
            } elseif (in_array($mime, self::IMAGE_TYPES, true)) {
                $content[] = ['type' => 'input_image', 'image_url' => $dataUrl, 'detail' => 'auto'];
            }
        }

        return $content;
    }

    private function parseResponse(array $response, string $requestedModel): array
    {
        $model = $response['model'] ?? $requestedModel;
        $inputTokens = data_get($response, 'usage.input_tokens');
        $outputTokens = data_get($response, 'usage.output_tokens');
        if (($response['status'] ?? null) !== 'completed') {
            $reason = data_get($response, 'incomplete_details.reason') === 'max_output_tokens'
                ? 'max_tokens' : 'openai_response_not_completed';
            throw new ExtractionFailedException($reason, $model, $inputTokens, $outputTokens);
        }

        $text = '';
        foreach ($response['output'] ?? [] as $item) {
            if (($item['type'] ?? null) !== 'message') {
                continue;
            }
            foreach ($item['content'] ?? [] as $part) {
                if (($part['type'] ?? null) === 'refusal') {
                    throw new ExtractionFailedException('refusal', $model, $inputTokens, $outputTokens);
                }
                if (($part['type'] ?? null) === 'output_text') {
                    $text .= $part['text'] ?? '';
                }
            }
        }

        $data = json_decode($text, true);
        if (! is_array($data) || ! is_string($data['classification'] ?? null)) {
            throw new ExtractionFailedException('malformed_output', $model, $inputTokens, $outputTokens);
        }

        $booking = ExtractionSchema::emptyBooking();

        return [
            'classification' => $data['classification'],
            'is_booking' => ($data['is_booking'] ?? false) === true,
            'booking' => array_replace($booking, array_intersect_key((array) ($data['booking'] ?? []), $booking)),
            'confidence' => max(0, min(1, (float) ($data['confidence'] ?? 0))),
            'missing_fields' => array_values(array_filter((array) ($data['missing_fields'] ?? []), 'is_string')),
            'is_forwarded' => ($data['is_forwarded'] ?? false) === true,
            'original_sent_at' => is_string($data['original_sent_at'] ?? null) ? $data['original_sent_at'] : null,
            'provider' => 'openai',
            'model' => $model,
            'input_tokens' => $inputTokens,
            'output_tokens' => $outputTokens,
        ];
    }
}
