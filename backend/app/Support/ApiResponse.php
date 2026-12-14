<?php

namespace App\Support;

use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Http\Resources\Json\ResourceCollection;

/**
 * Builds the standard envelope from docs/CONTRACTS.md §1.1.
 * Controllers must return through this class so the mobile client sees one shape.
 */
final class ApiResponse
{
    public static function success(mixed $data = null, string $message = 'OK', int $status = 200, array $meta = []): JsonResponse
    {
        $body = ['success' => true, 'message' => $message, 'data' => self::resolve($data)];
        if ($meta !== []) {
            $body['meta'] = $meta;
        }

        return response()->json($body, $status);
    }

    public static function created(mixed $data = null, string $message = 'Created'): JsonResponse
    {
        return self::success($data, $message, 201);
    }

    /**
     * @param  class-string<JsonResource>|null  $resource
     */
    public static function paginated(LengthAwarePaginator $paginator, ?string $resource, string $message = 'OK', array $extraMeta = []): JsonResponse
    {
        $items = $resource ? $resource::collection($paginator->getCollection())->resolve() : $paginator->items();

        return self::success($items, $message, 200, array_merge([
            'current_page' => $paginator->currentPage(),
            'last_page' => $paginator->lastPage(),
            'per_page' => $paginator->perPage(),
            'total' => $paginator->total(),
        ], $extraMeta));
    }

    public static function error(string $code, string $message, int $status, array $details = [], array $headers = []): JsonResponse
    {
        $error = ['code' => $code];
        if ($details !== []) {
            $error['details'] = $details;
        }

        return response()->json(['success' => false, 'message' => $message, 'error' => $error], $status, $headers);
    }

    private static function resolve(mixed $data): mixed
    {
        return match (true) {
            $data instanceof ResourceCollection, $data instanceof JsonResource => $data->resolve(),
            default => $data,
        };
    }
}
