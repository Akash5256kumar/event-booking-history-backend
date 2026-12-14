<?php

namespace App\Services\Events;

use App\Models\AppSetting;

/**
 * Target markets for scheduled event collection. Stored in AppSetting `events.markets`
 * (admin-editable); falls back to config('booking.events.markets') and then to DEFAULTS.
 * Each market: {country, city?, latitude?, longitude?, providers?: string[]}.
 */
class EventMarkets
{
    public const SETTING_KEY = 'events.markets';

    /** Indian metros first, plus a small international list where provider coverage exists. */
    public const DEFAULTS = [
        ['country' => 'IN', 'city' => null],
        ['country' => 'IN', 'city' => 'Mumbai'],
        ['country' => 'IN', 'city' => 'Delhi'],
        ['country' => 'IN', 'city' => 'Bengaluru'],
        ['country' => 'IN', 'city' => 'Hyderabad'],
        ['country' => 'IN', 'city' => 'Chennai'],
        ['country' => 'IN', 'city' => 'Kolkata'],
        ['country' => 'IN', 'city' => 'Pune'],
        ['country' => 'IN', 'city' => 'Ahmedabad'],
        ['country' => 'IN', 'city' => 'Jaipur'],
        ['country' => 'IN', 'city' => 'Goa'],
        ['country' => 'US', 'city' => null],
        ['country' => 'GB', 'city' => null],
        ['country' => 'AE', 'city' => null],
        ['country' => 'SG', 'city' => null],
        ['country' => 'AU', 'city' => null],
    ];

    /** Approximate city centres, used for PredictHQ `within` radius searches. */
    public const CITY_COORDINATES = [
        'mumbai' => [19.0760, 72.8777], 'delhi' => [28.6139, 77.2090], 'bengaluru' => [12.9716, 77.5946],
        'hyderabad' => [17.3850, 78.4867], 'chennai' => [13.0827, 80.2707], 'kolkata' => [22.5726, 88.3639],
        'pune' => [18.5204, 73.8567], 'ahmedabad' => [23.0225, 72.5714], 'jaipur' => [26.9124, 75.7873],
        'goa' => [15.4909, 73.8278], 'london' => [51.5072, -0.1276], 'dubai' => [25.2048, 55.2708],
        'singapore' => [1.3521, 103.8198], 'sydney' => [-33.8688, 151.2093], 'new york' => [40.7128, -74.0060],
    ];

    /** @return list<array{country: string, city: ?string, latitude?: float, longitude?: float, providers?: list<string>}> */
    public function all(): array
    {
        $markets = AppSetting::get(self::SETTING_KEY) ?? config('booking.events.markets') ?? self::DEFAULTS;

        return array_values(array_map(fn (array $m) => $this->withCoordinates($m), array_filter((array) $markets, 'is_array')));
    }

    /** Markets applicable to one provider (a market may restrict itself to specific providers). */
    public function forProvider(string $providerKey): array
    {
        return array_values(array_filter(
            $this->all(),
            fn (array $m) => empty($m['providers']) || in_array($providerKey, $m['providers'], true),
        ));
    }

    private function withCoordinates(array $market): array
    {
        $city = isset($market['city']) ? mb_strtolower(trim((string) $market['city'])) : null;
        if ($city && ! isset($market['latitude']) && isset(self::CITY_COORDINATES[$city])) {
            [$market['latitude'], $market['longitude']] = self::CITY_COORDINATES[$city];
        }
        $market['country'] = strtoupper((string) ($market['country'] ?? 'IN'));
        $market['city'] = $market['city'] ?? null;

        return $market;
    }
}
