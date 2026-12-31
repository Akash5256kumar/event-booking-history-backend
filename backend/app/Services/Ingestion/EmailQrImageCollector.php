<?php

namespace App\Services\Ingestion;

use Closure;
use DOMDocument;
use DOMElement;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Throwable;

/**
 * Finds QR codes and barcodes that a booking email shows inside its HTML instead of attaching
 * them: images linked from the organiser's server or embedded as base64. They are returned in the
 * same shape as provider attachments so they are kept with the booking like any e-ticket.
 *
 * Only images that look like a QR code are fetched (never every picture in the mail), over HTTPS,
 * from public hosts only, without redirects and within the attachment size limit.
 */
class EmailQrImageCollector
{
    /** At most this many QR images are kept from one email. */
    private const MAX_IMAGES = 3;

    /** Words in an image's URL, alt text, class or id that mark it as a scannable code. */
    private const HINT = '/(?<![a-z0-9])qr|bar[-_ ]?code|entry[-_ ]?pass|ticket[-_ ]?code/i';

    /** Public QR generators whose images are QR codes whatever their URL says. */
    private const QR_HOSTS = ['api.qrserver.com', 'quickchart.io', 'chart.googleapis.com', 'qrcode.tec-it.com', 'barcode.tec-it.com'];

    /** @var Closure(string): list<string> */
    private readonly Closure $resolve;

    /** @param  (Closure(string): list<string>)|null  $resolve  host name to its IP addresses */
    public function __construct(?Closure $resolve = null)
    {
        $this->resolve = $resolve ?? fn (string $host): array => gethostbynamel($host) ?: [];
    }

    /**
     * @return list<array{filename: string, mime_type: string, size: int, content: string}>
     */
    public function collect(?string $html): array
    {
        if ($html === null || ! Str::contains($html, '<img', true)) {
            return [];
        }

        $images = [];
        $seen = [];
        foreach ($this->qrSources($html) as $source) {
            if (count($images) >= self::MAX_IMAGES) {
                break;
            }
            $image = str_starts_with(strtolower($source), 'data:') ? $this->fromDataUri($source) : $this->download($source);
            if ($image === null || isset($seen[$hash = hash('sha256', $image['content'])])) {
                continue;
            }
            $seen[$hash] = true;
            $extension = Str::after($image['mime_type'], 'image/');
            $images[] = [
                'filename' => 'qr-code'.(count($images) > 0 ? '-'.(count($images) + 1) : '').'.'.($extension === 'jpeg' ? 'jpg' : $extension),
                'mime_type' => $image['mime_type'],
                'size' => strlen($image['content']),
                'content' => $image['content'],
            ];
        }

        return $images;
    }

    /** @return list<string> image sources (https URLs or data URIs) that look like QR codes */
    private function qrSources(string $html): array
    {
        $document = new DOMDocument;
        $previous = libxml_use_internal_errors(true);
        try {
            $document->loadHTML('<?xml encoding="UTF-8">'.$html, LIBXML_NONET | LIBXML_NOERROR | LIBXML_NOWARNING);
        } finally {
            libxml_clear_errors();
            libxml_use_internal_errors($previous);
        }

        $sources = [];
        foreach ($document->getElementsByTagName('img') as $img) {
            /** @var DOMElement $img */
            $src = trim(html_entity_decode($img->getAttribute('src'), ENT_QUOTES | ENT_HTML5));
            if ($src === '' || $this->isTrackingPixel($img)) {
                continue;
            }
            $isData = str_starts_with(strtolower($src), 'data:image/');
            $isHttps = str_starts_with(strtolower($src), 'https://');
            if (! $isData && ! $isHttps) {
                continue; // cid: images are real attachments; plain http is not fetched
            }
            $label = implode(' ', [$isData ? '' : $src, $img->getAttribute('alt'), $img->getAttribute('title'), $img->getAttribute('class'), $img->getAttribute('id')]);
            $host = $isHttps ? strtolower((string) parse_url($src, PHP_URL_HOST)) : '';
            if (preg_match(self::HINT, $label) === 1 || in_array($host, self::QR_HOSTS, true)) {
                $sources[] = $src;
            }
        }

        return array_values(array_unique($sources));
    }

    private function isTrackingPixel(DOMElement $img): bool
    {
        $width = (int) $img->getAttribute('width');
        $height = (int) $img->getAttribute('height');

        return ($width > 0 && $width < 40) || ($height > 0 && $height < 40);
    }

    /** @return array{mime_type: string, content: string}|null */
    private function fromDataUri(string $uri): ?array
    {
        if (preg_match('#^data:(image/(?:png|jpe?g|gif|webp));base64,(.+)$#is', $uri, $match) !== 1) {
            return null;
        }
        $content = base64_decode(preg_replace('/\s+/', '', $match[2]) ?? '', true);

        return $this->image($content === false ? '' : $content, strtolower(str_replace('jpg', 'jpeg', $match[1])));
    }

    /** @return array{mime_type: string, content: string}|null */
    private function download(string $url): ?array
    {
        $host = parse_url($url, PHP_URL_HOST);
        if (! is_string($host) || ! $this->isPublicHost($host)) {
            return null;
        }

        try {
            $response = Http::timeout(10)->connectTimeout(5)->withOptions(['allow_redirects' => false])
                ->accept('image/*')->get($url);
        } catch (Throwable) {
            return null;
        }
        if (! $response->successful()) {
            return null;
        }
        $mime = strtolower(trim(Str::before((string) $response->header('Content-Type'), ';')));

        return $this->image($response->body(), $mime);
    }

    /** @return array{mime_type: string, content: string}|null */
    private function image(string $content, string $mime): ?array
    {
        $allowed = array_filter(config('integrations.attachments.mime_types', []), fn (string $type) => str_starts_with($type, 'image/'));
        if ($content === '' || strlen($content) > (int) config('integrations.attachments.max_bytes') || ! in_array($mime, $allowed, true)) {
            return null;
        }

        return ['mime_type' => $mime, 'content' => $content];
    }

    /** True only when every address the host resolves to is public (no SSRF into the server's network). */
    private function isPublicHost(string $host): bool
    {
        $addresses = ($this->resolve)($host);
        if ($addresses === []) {
            return false;
        }
        foreach ($addresses as $address) {
            if (filter_var($address, FILTER_VALIDATE_IP, FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE) === false) {
                return false;
            }
        }

        return true;
    }
}
