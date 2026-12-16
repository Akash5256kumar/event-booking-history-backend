@extends('layouts.public')

@section('title', 'Terms & Conditions')

@section('content')
    <h1>Terms &amp; Conditions</h1>
    <p>These terms govern your use of SolutionBowl. By using the service, you agree to them.</p>

    <h2>Your account</h2>
    <p>Keep your account credentials secure and connect only email accounts and calendars you are authorized to use. You can disconnect a linked account or delete your SolutionBowl account from the app.</p>

    <h2>Bookings and events</h2>
    <p>SolutionBowl helps you organize booking information, tickets, events, and reminders. The merchant, venue, or booking provider handles the underlying reservation, payment, cancellation, and refund. Confirm important details such as dates, prices, and entry requirements with that provider.</p>
    <p>Imported details can be incomplete or out of date, and delivery of reminders depends on your device and connected services. Keep your original confirmations and tickets for reference.</p>

    <h2>Acceptable use</h2>
    <p>Use the service lawfully and upload only content you have permission to share. Do not attempt to access someone else’s data or interfere with the service or its security.</p>

    <h2>Third-party services and privacy</h2>
    <p>Connected providers may apply their own terms and may limit or suspend access to their services. The <a href="{{ route('privacy-policy', absolute: false) }}">Privacy Policy</a> explains how SolutionBowl handles your data and how to remove it.</p>

    @if (config('app.support_email'))
        <h2>Contact</h2>
        <p>Email <a href="mailto:{{ config('app.support_email') }}">{{ config('app.support_email') }}</a> with questions about these terms.</p>
    @endif
@endsection
