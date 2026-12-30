import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// How a position is obtained without asking the user anything; a seam so
/// tests can control the fix and how long it takes.
final deviceLocationProvider = Provider<Future<LatLng?> Function()>(
  (ref) => currentDeviceLocation,
);

/// Fetches the device position, or null when permission is missing or no fix
/// arrives in time. Never asks for the permission.
///
/// [chosenByUser] says that somebody just asked for the position. Only then may
/// Google's location service ask to turn on "Location Accuracy" or the location
/// itself. Everywhere else Android's own location service is used, which asks
/// nothing: a declined question returns to the app, and what reads the position
/// on every return would bring the question back without end.
Future<LatLng?> currentDeviceLocation({
  bool chosenByUser = false,
  Duration timeLimit = const Duration(seconds: 15),
}) async {
  try {
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return null;
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings:
          !chosenByUser && defaultTargetPlatform == TargetPlatform.android
          ? AndroidSettings(forceLocationManager: true, timeLimit: timeLimit)
          : LocationSettings(timeLimit: timeLimit),
    );
    return LatLng(position.latitude, position.longitude);
  } on Exception {
    return null;
  }
}
