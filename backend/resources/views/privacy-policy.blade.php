@extends('layouts.public')

@section('title', 'Privacy Policy')

@section('content')
    <h1>Privacy Policy</h1>
    <p>This policy explains how SolutionBowl handles information when you use the app and its booking, calendar, and event features.</p>

    <h2>Information we collect</h2>
    <ul>
        <li>Account details, such as your name and email address. If you sign in with Google or Apple, we use identity information from that provider to sign you in.</li>
        <li>Bookings and reminders you create, files you upload, and preferences and device registration tokens used to deliver notifications.</li>
        <li>When you connect Gmail or Outlook, we read message details and content to find booking confirmations, tickets, cancellations, and related updates. For relevant messages we may also read supported attachments to extract booking details.</li>
        <li>When you connect Google Calendar, we read events from your primary calendar so you can view them in SolutionBowl.</li>
    </ul>

    <h2>How we use and share information</h2>
    <p>We use this information to run your account, organize bookings, show calendar events, send reminders, and maintain the security of the service. Gmail access is read-only. SolutionBowl does not send, edit, or delete Gmail messages.</p>
    <p>Service providers may process data on our behalf for hosting, private file storage, and delivery of emails or push notifications. If external AI extraction is enabled, relevant message text or supported attachments may be sent to the configured extraction provider, such as Anthropic or OpenAI, to identify booking details.</p>
    <p>SolutionBowl’s use and transfer of information received from Google APIs is subject to the <a href="https://developers.google.com/terms/api-services-user-data-policy">Google API Services User Data Policy</a>, including its Limited Use requirements. We do not sell Google user data or use it for advertising. We do not use Google Workspace APIs or data obtained from them to develop, improve, or train non-personalized AI or machine learning models.</p>

    <h2>Storage and retention</h2>
    <p>SolutionBowl stores imported booking and calendar details on its backend to make them available in the app. We encrypt stored OAuth credentials and raw email content, and keep uploaded documents in private storage. Raw email content is scheduled for removal after {{ config('booking.privacy.raw_content_retention_days') }} days. Imported records can remain in your account until you remove them.</p>

    <h2>Manage or delete your data</h2>
    <p>Disconnect Gmail, Outlook, or Google Calendar in the app to stop future sync. When disconnecting an email account, you can choose to remove its imported data. Bookings also supported by another source may be kept. You can also revoke Google access from your <a href="https://myaccount.google.com/connections">Google Account connections</a>.</p>
    <p>In your SolutionBowl profile, open <strong>Privacy &amp; Data</strong> to export your account data or delete your account and its stored booking data and documents.</p>

    @if (config('app.support_email'))
        <h2>Privacy contact</h2>
        <p>Email <a href="mailto:{{ config('app.support_email') }}">{{ config('app.support_email') }}</a> with privacy questions or requests.</p>
    @endif
@endsection
