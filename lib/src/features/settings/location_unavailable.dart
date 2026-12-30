import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import 'location_permission.dart';

/// Says why there is no location: the app may not use it, or no position
/// arrived. Where only the system settings can change the permission, the
/// message has a button that opens them. [state] is the answer of
/// [LocationPermissionService.ensure], not a fresh status: see
/// [LocationPermissionService.request].
void showLocationUnavailable(
  ScaffoldMessengerState messenger,
  AppLocalizations l10n,
  LocationPermissionService service,
  LocationPermissionState state,
) {
  if (!messenger.mounted) {
    return;
  }
  final denied =
      state == LocationPermissionState.askable ||
      state == LocationPermissionState.systemSettingsOnly;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          denied ? l10n.captureLocationDenied : l10n.captureLocationFailed,
        ),
        action: state == LocationPermissionState.systemSettingsOnly
            ? SnackBarAction(
                label: l10n.settingsOpenSystemSettings,
                onPressed: service.openSystemSettings,
              )
            : null,
        // With a button, the message would stay until someone closes it.
        persist: false,
        duration: const Duration(seconds: 6),
      ),
    );
}
