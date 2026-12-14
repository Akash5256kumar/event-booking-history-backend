<?php

namespace App\Http\Middleware;

use App\Support\AuditLogger;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class AuditAdminRequest
{
    public function handle(Request $request, Closure $next): Response
    {
        AuditLogger::log('admin.request', $request->user(), metadata: [
            'method' => $request->method(),
            'route' => $request->route()->uri(),
        ]);

        return $next($request);
    }
}
