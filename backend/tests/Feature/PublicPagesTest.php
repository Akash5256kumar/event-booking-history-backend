<?php

namespace Tests\Feature;

use Tests\TestCase;

class PublicPagesTest extends TestCase
{
    public function test_homepage_links_to_both_legal_pages_for_guests(): void
    {
        $response = $this->get('/');

        $response->assertOk()
            ->assertSee('Tracely')
            ->assertSee('href="/privacy-policy"', false)
            ->assertSee('href="/terms-and-conditions"', false)
            ->assertCookieMissing(config('session.cookie'));
    }

    public function test_guests_can_open_both_legal_pages_directly(): void
    {
        config(['app.support_email' => 'support@example.com']);

        $this->get('/privacy-policy')->assertOk()
            ->assertSee('<h1>Privacy Policy</h1>', false)
            ->assertSee('Limited Use')
            ->assertSee('mailto:support@example.com')
            ->assertCookieMissing(config('session.cookie'));

        $this->get('/terms-and-conditions')->assertOk()
            ->assertSee('<h1>Terms &amp; Conditions</h1>', false)
            ->assertSee('mailto:support@example.com')
            ->assertCookieMissing(config('session.cookie'));
    }

    public function test_guests_can_open_the_account_deletion_page(): void
    {
        config(['app.support_email' => 'support@example.com']);

        $this->get('/delete-account')->assertOk()
            ->assertSee('<h1>Delete your Tracely account</h1>', false)
            ->assertSee('Privacy &amp; Data', false)
            ->assertSee('mailto:support@example.com', false)
            ->assertCookieMissing(config('session.cookie'));
    }
}
