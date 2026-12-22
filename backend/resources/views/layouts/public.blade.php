<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>@yield('title') | Tracely</title>
    <style>
        :root { color-scheme: light; }
        body { margin: 0; color: #17233b; background: #f5f7fb; font: 1rem/1.65 system-ui, sans-serif; }
        header, footer { background: #fff; }
        header { border-bottom: 1px solid #dce2ee; }
        footer { border-top: 1px solid #dce2ee; }
        .container { width: min(44rem, calc(100% - 3rem)); margin-inline: auto; }
        header .container, footer .container { padding-block: 1rem; }
        main { padding-block: clamp(2.5rem, 7vw, 4.5rem); }
        header a { color: inherit; font-size: 1.125rem; font-weight: 750; text-decoration: none; }
        h1, h2 { line-height: 1.15; }
        h1 { margin: 0 0 1rem; font-size: clamp(2rem, 6vw, 3.25rem); letter-spacing: -.035em; }
        h2 { margin: 2rem 0 .6rem; font-size: 1.25rem; }
        p, ul { margin: 0 0 .85rem; }
        p:last-child { margin-bottom: 0; }
        a { color: #224f9b; text-underline-offset: .18em; overflow-wrap: anywhere; }
        nav { display: flex; flex-wrap: wrap; column-gap: 1.5rem; row-gap: .5rem; }
    </style>
</head>
<body>
    <header>
        <div class="container">
            <a href="{{ route('home', absolute: false) }}">Tracely</a>
        </div>
    </header>

    <main class="container">
        @yield('content')
    </main>

    <footer>
        <nav class="container" aria-label="Legal">
            <a href="{{ route('privacy-policy', absolute: false) }}">Privacy Policy</a>
            <a href="{{ route('terms-and-conditions', absolute: false) }}">Terms &amp; Conditions</a>
            <a href="{{ route('delete-account', absolute: false) }}">Delete account</a>
        </nav>
    </footer>
</body>
</html>
