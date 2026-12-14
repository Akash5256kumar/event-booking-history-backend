<?php

namespace App\Services\Extraction;

use Smalot\PdfParser\Parser;
use Throwable;

/** Text layer extraction for PDFs (smalot/pdfparser). Scanned PDFs yield no text — the AI provider reads those. */
final class AttachmentTextExtractor
{
    public const MAX_CHARS = 30000;

    public function pdfText(string $binary): ?string
    {
        try {
            $text = (new Parser)->parseContent($binary)->getText();
        } catch (Throwable) {
            return null; // corrupt / encrypted PDF: treated as "no text layer"
        }
        $text = trim(preg_replace("/[ \t]+/", ' ', $text) ?? '');

        return $text === '' ? null : mb_substr($text, 0, self::MAX_CHARS);
    }

    public static function isPdf(?string $mime): bool
    {
        return strtolower((string) $mime) === 'application/pdf';
    }

    public static function isImage(?string $mime): bool
    {
        return str_starts_with(strtolower((string) $mime), 'image/');
    }
}
