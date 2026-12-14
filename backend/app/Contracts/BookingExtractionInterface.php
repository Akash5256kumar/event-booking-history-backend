<?php

namespace App\Contracts;

/**
 * Spec §13: provider-agnostic AI extraction. Input is untrusted content:
 * ['subject' => ?string, 'sender' => ?string, 'received_at' => ?string, 'text' => string,
 *  'attachments' => list<array{filename, mime_type, content_base64}>, 'source_type' => string].
 * The LLM never writes to the database; callers persist only validated output.
 */
interface BookingExtractionInterface
{
    /** @return array{classification: string, is_booking: bool, confidence: float} */
    public function classify(array $input): array;

    /**
     * @return array{classification: string, is_booking: bool, booking: array|null, confidence: float,
     *               missing_fields: list<string>, model: string|null, input_tokens: int|null, output_tokens: int|null}
     */
    public function extract(array $input): array;

    /** Deterministic schema + business-rule validation. @return array{valid: bool, data: array, errors: array} */
    public function validate(array $data): array;
}
