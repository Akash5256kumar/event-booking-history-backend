<?php

namespace App\Integrations\Email\Support;

/** Converts HTML mail bodies to readable plain text (no external dependencies). */
final class HtmlText
{
    public static function toText(string $html): string
    {
        $html = preg_replace('#<(script|style|head)\b[^>]*>.*?</\1>#is', ' ', $html) ?? $html;
        $html = preg_replace('#<br\s*/?>#i', "\n", $html) ?? $html;
        $html = preg_replace('#</(p|div|tr|li|h[1-6]|table|section|article)>#i', "\n", $html) ?? $html;
        $html = preg_replace('#</t[dh]>#i', ' ', $html) ?? $html;
        $text = html_entity_decode(strip_tags($html), ENT_QUOTES | ENT_HTML5, 'UTF-8');

        return self::tidy($text);
    }

    public static function tidy(string $text): string
    {
        $text = str_replace(["\r\n", "\r", "\u{00A0}"], ["\n", "\n", ' '], $text);
        $lines = array_map(fn ($l) => trim(preg_replace('/[ \t]+/', ' ', $l) ?? $l), explode("\n", $text));
        $text = implode("\n", $lines);

        return trim(preg_replace("/\n{3,}/", "\n\n", $text) ?? $text);
    }

    /** Ensure valid UTF-8, converting from the declared charset when needed. */
    public static function utf8(string $value, ?string $charset = null): string
    {
        if (mb_check_encoding($value, 'UTF-8') && ($charset === null || strcasecmp($charset, 'utf-8') === 0 || strcasecmp($charset, 'us-ascii') === 0)) {
            return $value;
        }
        $from = $charset && in_array(strtoupper($charset), array_map('strtoupper', mb_list_encodings()), true) ? $charset : 'ISO-8859-1';
        $converted = @mb_convert_encoding($value, 'UTF-8', $from);

        return is_string($converted) ? $converted : mb_scrub($value, 'UTF-8');
    }
}
