import 'package:geocoding/geocoding.dart';

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

/// Resolves a free-text place name into coordinates.
abstract class LocationResolver {
  Future<GeoPoint?> resolve(String query);
}

class NoopLocationResolver implements LocationResolver {
  @override
  Future<GeoPoint?> resolve(String query) async => null;
}

/// Uses demo coordinates for known seed places, then platform geocoding.
class AppLocationResolver implements LocationResolver {
  AppLocationResolver({Geocoding? geocoding}) : _geocoding = geocoding;

  static const demoPlaces = <String, GeoPoint>{
    'local store': GeoPoint(37.7749, -122.4194),
    'grocery store': GeoPoint(37.7849, -122.4094),
    'party store': GeoPoint(37.7699, -122.4469),
  };

  Geocoding? _geocoding;

  Geocoding get _platformGeocoding => _geocoding ??= Geocoding();

  @override
  Future<GeoPoint?> resolve(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;

    final demo = demoPlaces[trimmed.toLowerCase()];
    if (demo != null) return demo;

    try {
      final results = await _platformGeocoding.locationFromAddress(trimmed);
      if (results.isEmpty) return null;
      final first = results.first;
      return GeoPoint(first.latitude, first.longitude);
    } catch (_) {
      return null;
    }
  }
}
