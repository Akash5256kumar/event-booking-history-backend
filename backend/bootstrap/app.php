<?php

use App\Http\Middleware\AssignRequestId;
use App\Http\Middleware\EnsureAdmin;
use App\Support\ApiException;
use App\Support\ApiResponse;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Auth\AuthenticationException;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;
use Illuminate\Http\Exceptions\ThrottleRequestsException;
use Illuminate\Http\Request;
use Illuminate\Validation\ValidationException;
use Symfony\Component\HttpKernel\Exception\AccessDeniedHttpException;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware): void {
        $middleware->api(prepend: [AssignRequestId::class]);
        $middleware->alias(['admin' => EnsureAdmin::class]);
        // API clients are token based; never redirect to a login page.
        $middleware->redirectGuestsTo(fn () => null);
    })
    ->withExceptions(function (Exceptions $exceptions): void {
        $isApi = fn (Request $request) => $request->is('api/*') || $request->expectsJson();
        $exceptions->shouldRenderJsonWhen($isApi);

        // Map every failure to the contract envelope (docs/CONTRACTS.md §1.2).
        // Internal exception messages are never sent to clients.
        $exceptions->render(function (Throwable $e, Request $request) use ($isApi) {
            if (! $isApi($request)) {
                return null;
            }

            return match (true) {
                $e instanceof ApiException => ApiResponse::error($e->errorCode, $e->getMessage(), $e->status, $e->details),
                $e instanceof ValidationException => ApiResponse::error('VALIDATION_ERROR', $e->getMessage(), 422, $e->errors()),
                $e instanceof AuthenticationException => ApiResponse::error('UNAUTHENTICATED', 'Unauthenticated.', 401),
                $e instanceof AuthorizationException, $e instanceof AccessDeniedHttpException => ApiResponse::error('FORBIDDEN', 'This action is not allowed.', 403),
                // Not-owned resources also land here so existence is never leaked.
                $e instanceof ModelNotFoundException, $e instanceof NotFoundHttpException => ApiResponse::error('NOT_FOUND', 'Resource not found.', 404),
                $e instanceof ThrottleRequestsException => ApiResponse::error('RATE_LIMITED', 'Too many requests. Please try again shortly.', 429, [], $e->getHeaders()),
                $e instanceof HttpExceptionInterface => ApiResponse::error('HTTP_ERROR', 'Request could not be completed.', $e->getStatusCode()),
                default => ApiResponse::error('SERVER_ERROR', 'Something went wrong. Please try again.', 500),
            };
        });
    })->create();
