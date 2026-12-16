<?php

namespace App\Mail;

use Illuminate\Bus\Queueable;
use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;
use Illuminate\Queue\SerializesModels;

/** Plain-text email sent once an email history import has finished processing. */
class HistoryImportCompleted extends Mailable
{
    use Queueable, SerializesModels;

    public function __construct(public readonly string $name, public readonly string $summary) {}

    public function envelope(): Envelope
    {
        return new Envelope(subject: 'Your email history is ready');
    }

    public function content(): Content
    {
        return new Content(text: 'mail.history-import-completed');
    }
}
