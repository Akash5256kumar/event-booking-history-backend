@extends('layouts.public')

@section('title', 'Delete your account')

@section('content')
    <h1>Delete your Tracely account</h1>
    <p>You can delete your Tracely account and its data at any time from inside the Tracely app.</p>

    <h2>Steps to delete your account</h2>
    <ol>
        <li>Open the Tracely app and sign in.</li>
        <li>Tap <strong>Profile</strong> in the bottom bar.</li>
        <li>Open <strong>Privacy &amp; Data</strong>.</li>
        <li>Tap <strong>Delete account</strong>.</li>
        <li>Type <strong>DELETE</strong> to confirm, and enter your password if your account has one.</li>
    </ol>
    <p>Your account is deleted right away and you are signed out.</p>

    @if (config('app.support_email'))
        <p>Can’t open the app? Email <a href="mailto:{{ config('app.support_email') }}?subject=Delete%20my%20Tracely%20account">{{ config('app.support_email') }}</a> from the email address of your account and ask us to delete it. We complete these requests within 30 days.</p>
    @endif

    <h2>What is deleted</h2>
    <ul>
        <li>Your account details: name, email address, password and profile photo.</li>
        <li>All bookings, tickets, reminders and preferences.</li>
        <li>Uploaded documents, removed from private storage.</li>
        <li>Imported email data, and connected Gmail, Outlook and Google Calendar access. We revoke the access tokens with the provider.</li>
        <li>Notification device tokens and sign-in sessions.</li>
    </ul>

    <h2>What is kept</h2>
    <p>We keep a short security log entry that records that an account was deleted. It holds no bookings, emails or documents.</p>

    <h2>Delete some data without deleting your account</h2>
    <ul>
        <li>Disconnect an email account in <strong>Profile &gt; Connected Accounts</strong> and choose to remove the bookings imported from it.</li>
        <li>Delete single bookings, reminders or documents in the app.</li>
        <li>Remove Tracely’s Google access any time from your <a href="https://myaccount.google.com/connections">Google Account connections</a>.</li>
    </ul>
    <p>See the <a href="{{ route('privacy-policy', absolute: false) }}">Privacy Policy</a> for more on how Tracely handles your data.</p>
@endsection
