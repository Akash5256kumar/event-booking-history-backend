import 'package:geolocator/geolocator.dart';

/// Outcome of asking for the phone's approximate location.
sealed class NearbyLocation {
  const NearbyLocation();
}

/// Where the user is, rounded to about 1 km: enough to find nearby events
/// without sending a precise position to the server.
class Located extends NearbyLocation {
  Located(double latitude, double longitude)
    : latitude = _round(latitude),
      longitude = _round(longitude);

  final double latitude;
  final double longitude;

  static double _round(double value) => (value * 100).roundToDouble() / 100;

  @override
  bool operator ==(Object other) =>
      other is Located &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

/// The user said no. [forever] means Android/iOS will not ask again, so only
/// the app settings can turn it back on.
class LocationDenied extends NearbyLocation {
  const LocationDenied({required this.forever});
  final bool forever;
}

/// Location (GPS) is switched off on the phone.
class LocationOff extends NearbyLocation {
  const LocationOff();
}

/// The phone could not tell where it is in time.
class LocationUnavailable extends NearbyLocation {
  const LocationUnavailable();
}

/// Asks for "while using the app", approximate location only.
abstract class NearbyLocator {
  Future<NearbyLocation> current();
  Future<void> openAppSettings();
  Future<void> openLocationSettings();
}

class GeolocatorNearbyLocator implements NearbyLocator {
  const GeolocatorNearbyLocator();

  @override
  Future<NearbyLocation> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationOff();
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const LocationDenied(forever: false);
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationDenied(forever: true);
      }
      final last = await Geolocator.getLastKnownPosition();
      final position =
          last != null &&
              DateTime.now().difference(last.timestamp) <
                  const Duration(minutes: 30)
          ? last
          : await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.low,
                timeLimit: Duration(seconds: 15),
              ),
            );
      return Located(position.latitude, position.longitude);
    } on Exception {
      return const LocationUnavailable();
    }
  }

  @override
  Future<void> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();
}

/// The locator the Events page uses; tests swap in a fake.
NearbyLocator nearbyLocator = const GeolocatorNearbyLocator();
