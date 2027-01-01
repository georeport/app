import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre/maplibre.dart' hide Position;
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../brand/georeport_colors.dart';
import '../../map/map_style.dart';
import '../../widgets/page_width.dart';
import '../settings/location_permission.dart';
import '../settings/location_unavailable.dart';

/// Full-screen location chooser: the pin stays centered, the map moves under
/// it. Returns the chosen position, or null when dismissed. Confirmation
/// unlocks only once there is a deliberate position: an initial suggestion,
/// a pan, or a located fix; a user who never moved the world-view map cannot
/// accidentally submit its arbitrary center.
class LocationPickerScreen extends ConsumerStatefulWidget {
  const LocationPickerScreen({this.initial, super.key});

  final LatLng? initial;

  @override
  ConsumerState<LocationPickerScreen> createState() =>
      _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  MapController? _controller;
  bool _locating = false;
  late bool _positioned = widget.initial != null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final initial = widget.initial;
    final ready = _controller != null && _positioned;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.captureLocationTitle)),
      body: Stack(
        children: [
          MapLibreMap(
            options: MapOptions(
              initStyle: mapStyleUrl,
              initCenter: Geographic(
                lon: initial?.longitude ?? 137.0,
                lat: initial?.latitude ?? 37.0,
              ),
              initZoom: initial == null ? 3 : 16,
            ),
            onMapCreated: (controller) =>
                setState(() => _controller = controller),
            onEvent: (event) {
              if (event is MapEventUserInput && !_positioned) {
                setState(() => _positioned = true);
              }
            },
            children: const [SourceAttribution()],
          ),
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 36),
                child: Icon(
                  Icons.place,
                  size: 40,
                  // The map is light in both themes.
                  color: GeoreportColors.lightReport,
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            bottom: 96,
            child: IconButton.filledTonal(
              icon: _locating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              tooltip: l10n.captureUseCurrentLocation,
              onPressed: _locating || _controller == null
                  ? null
                  : _moveToCurrentLocation,
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding:
              const EdgeInsets.all(16) +
              EdgeInsets.symmetric(
                horizontal: pageMargin(MediaQuery.sizeOf(context).width),
              ),
          child: FilledButton(
            onPressed: !ready
                ? null
                : () {
                    final camera = _controller?.getCamera();
                    if (camera == null) {
                      return;
                    }
                    Navigator.pop(
                      context,
                      LatLng(
                        camera.center.lat.toDouble(),
                        camera.center.lon.toDouble(),
                      ),
                    );
                  },
            child: Text(l10n.captureUseThisLocation),
          ),
        ),
      ),
    );
  }

  Future<void> _moveToCurrentLocation() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final permissions = ref.read(locationPermissionServiceProvider);
    var permission = LocationPermissionState.unknown;
    setState(() => _locating = true);
    try {
      permission = await permissions.ensure();
      if (permission == LocationPermissionState.askable ||
          permission == LocationPermissionState.systemSettingsOnly) {
        showLocationUnavailable(messenger, l10n, permissions, permission);
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 15),
        ),
      );
      await _controller?.moveCamera(
        center: Geographic(lon: position.longitude, lat: position.latitude),
        zoom: 16,
      );
      if (mounted && !_positioned) {
        setState(() => _positioned = true);
      }
    } on Exception {
      showLocationUnavailable(messenger, l10n, permissions, permission);
    } finally {
      if (mounted) {
        setState(() => _locating = false);
      }
    }
  }
}
