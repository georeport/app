import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:georeport/src/capture/device_location.dart';
import 'package:latlong2/latlong.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What the plugin was asked for: whether to leave out Google's service.
  late List<Object?> withoutGoogle;

  setUp(() {
    withoutGoogle = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter.baseflow.com/geolocator'),
          (call) async {
            if (call.method == 'checkPermission') {
              return LocationPermission.whileInUse.index;
            }
            final arguments = call.arguments as Map<Object?, Object?>;
            withoutGoogle.add(arguments['forceLocationManager']);
            return {'latitude': 34.7, 'longitude': 135.3, 'timestamp': 0};
          },
        );
  });

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('on Android an automatic reading cannot bring up a question', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    expect(await currentDeviceLocation(), const LatLng(34.7, 135.3));
    expect(withoutGoogle, [true]);
  });

  test("Google's service may ask when somebody chose their position", () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await currentDeviceLocation(chosenByUser: true);
    expect(withoutGoogle, [isNot(true)]);
  });

  test('works without Android settings on iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    expect(await currentDeviceLocation(), const LatLng(34.7, 135.3));
    expect(withoutGoogle, [null]);
  });
}
