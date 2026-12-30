import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// How a position is obtained without asking for permission; a seam so tests
/// can control the fix and how long it takes.
final deviceLocationProvider = Provider<Future<LatLng?> Function()>(
  (ref) => currentDeviceLocation,
);

/// Fetches the device position, or null when permission is missing or no fix
/// arrives in time. Never asks for the permission, so no dialog interrupts the
/// calling flow.
Future<LatLng?> currentDeviceLocation({
  Duration timeLimit = const Duration(seconds: 15),
}) async {
  try {
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return null;
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(timeLimit: timeLimit),
    );
    return LatLng(position.latitude, position.longitude);
  } on Exception {
    return null;
  }
}
