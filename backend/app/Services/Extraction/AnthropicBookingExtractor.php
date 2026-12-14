<?php

namespace App\Services\Extraction;

use Anthropic\Client;
use Anthropic\Core\Exceptions\APIConnectionException;
use Anthropic\Core\Exceptions\APIStatusException;
use Anthropic\Core\Exceptions\AuthenticationException;
use Anthropic\Core\Exceptions\InternalServerException;
use Anthropic\Core\Exceptions\PermissionDeniedException;
use Anthropic\Core\Exceptions\RateLimitException;
use Anthropic\Core\Exceptions\RequestTimeoutException;
use Anthropic\Core\Exceptions\RetryableException;
use Anthropic\Messages\Message;
use App\Contracts\BookingExtractionInterface;
use App\Services\Extraction\Exceptions\ExtractionFailedException;
use App\Services\Extraction\Exceptions\RetryableExtractionException;

/**
 * Claude-backed extractor (official anthropic-ai/sdk). One Messages call per
 * record does classification + extraction with strict structured output.
 */
final class AnthropicBookingExtractor implements BookingExtractionInterface, SupportsBinaryAttachments
{
    public const PROVIDER = 'anthropic';

    private const MAX_TOKENS = 8000;

    private const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/gif', 'image/webp'];

    public function __construct(
        private readonly Client $client,
        private readonly string $model,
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
        $message = $this->send($this->buildRequest($input));

        return $this->parseResponse($message);
    }

    public function validate(array $data): array
    {
        return $this->validator->validate($data, $data['_fallback_timezone'] ?? null);
    }

    /**
     * Request arguments (named args for MessagesService::create). Public for unit tests.
     *
     * @return array<string, mixed>
     */
    public function buildRequest(array $input): array
    {
        $content = [];
        // Documents/images first, then the text (recommended ordering for document input).
        foreach ($input['attachments'] ?? [] as $attachment) {
            $data = $attachment['content_base64'] ?? null;
            $mime = strtolower((string) ($attachment['mime_type'] ?? ''));
            if (! is_string($data) || $data === '') {
                continue;
            }
            $data = preg_replace('/\s+/', '', $data);
            if ($mime === 'application/pdf') {
                $content[] = ['type' => 'document', 'source' => ['type' => 'base64', 'mediaType' => 'application/pdf', 'data' => $data]];
            } elseif (in_array($mime === 'image/jpg' ? 'image/jpeg' : $mime, self::IMAGE_TYPES, true)) {
                $content[] = ['type' => 'image', 'source' => ['type' => 'base64', 'mediaType' => $mime === 'image/jpg' ? 'image/jpeg' : $mime, 'data' => $data]];
            }
        }
        $content[] = ['type' => 'text', 'text' => $this->prompts->userText($input)];

        return [
            'model' => $this->model,
            'maxTokens' => self::MAX_TOKENS,
            // Stable system prompt first with a cache breakpoint (prompt caching).
            'system' => [['type' => 'text', 'text' => PromptBuilder::SYSTEM_PROMPT, 'cacheControl' => ['type' => 'ephemeral']]],
            'messages' => [['role' => 'user', 'content' => $content]],
            'outputConfig' => [
                'effort' => 'low',
                'format' => ['type' => 'json_schema', 'schema' => ExtractionSchema::jsonSchema()],
            ],
        ];
    }

    /** Public for unit tests. */
    public function parseResponse(Message $message): array
    {
        $model = $message->model;
        $in = $message->usage->inputTokens ?? null;
        $out = $message->usage->outputTokens ?? null;

        if ($message->stopReason === 'refusal') {
            throw new ExtractionFailedException('refusal', $model, $in, $out);
        }
        if ($message->stopReason === 'max_tokens') {
            throw new ExtractionFailedException('max_tokens', $model, $in, $out);
        }

        $text = '';
        foreach ($message->content as $block) {
            if ($block->type === 'text') {
                $text .= $block->text;
            }
        }
        $json = json_decode($text, true);
        if (! is_array($json) || ! isset($json['classification'])) {
            throw new ExtractionFailedException('malformed_output', $model, $in, $out);
        }

        $booking = array_merge(ExtractionSchema::emptyBooking(), array_intersect_key((array) ($json['booking'] ?? []), ExtractionSchema::emptyBooking()));

        return [
            'classification' => (string) $json['classification'],
            'is_booking' => (bool) ($json['is_booking'] ?? false),
            'booking' => $booking,
            'confidence' => max(0.0, min(1.0, (float) ($json['confidence'] ?? 0))),
            'missing_fields' => array_values(array_filter((array) ($json['missing_fields'] ?? []), 'is_string')),
            'is_forwarded' => (bool) ($json['is_forwarded'] ?? false),
            'original_sent_at' => is_string($json['original_sent_at'] ?? null) ? $json['original_sent_at'] : null,
            'provider' => self::PROVIDER,
            'model' => $model,
            'input_tokens' => $in,
            'output_tokens' => $out,
        ];
    }

    private function send(array $request): Message
    {
        try {
            return $this->client->messages->create(...$request);
        } catch (RateLimitException|InternalServerException|RequestTimeoutException|APIConnectionException|RetryableException $e) {
            // 429 / 5xx / 529 overloaded / network: retry the job with backoff.
            throw new RetryableExtractionException('AI provider temporarily unavailable ('.class_basename($e).').', 0, $e);
        } catch (AuthenticationException|PermissionDeniedException $e) {
            // Misconfiguration: keep the record retryable so it is not lost once credentials are fixed.
            throw new RetryableExtractionException('AI provider rejected credentials.', 0, $e);
        } catch (APIStatusException $e) {
            throw new ExtractionFailedException('api_error:'.class_basename($e), $this->model, previous: $e);
        }
    }
}
