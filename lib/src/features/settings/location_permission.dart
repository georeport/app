import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// What the settings screen says about the location permission, and what
/// it offers to do about it.
enum LocationPermissionState {
  /// Granted (while in use or always).
  granted,

  /// Never asked, or denied but askable again: the in-app request works.
  askable,

  /// Permanently denied: only the system settings can change it.
  systemSettingsOnly,

  /// The platform could not tell (emulators without services, rare).
  unknown,
}

/// Injectable wrapper over the plugin, so the section is testable and the
/// plugin surface stays in one place.
class LocationPermissionService {
  Future<LocationPermissionState> status() async =>
      _stateOf(await Geolocator.checkPermission());

  /// Asks, and returns the answer. On Android only this answer tells that the
  /// permission is permanently denied; [status] still says it can be asked for.
  ///
  /// Android can also close the question without an answer, and the plugin then
  /// never completes. The question covers the app, so once the app is back and
  /// no answer has come, this returns the [status] instead.
  Future<LocationPermissionState> request() async {
    final unanswered = Completer<LocationPermissionState>();
    Timer? wait;
    final lifecycle = AppLifecycleListener(
      onInactive: () => wait?.cancel(),
      onResume: () {
        wait?.cancel();
        wait = Timer(_answerDelay, () {
          if (!unanswered.isCompleted) {
            unanswered.complete(status());
          }
        });
      },
    );
    try {
      return await Future.any([
        Geolocator.requestPermission().then(_stateOf),
        unanswered.future,
      ]);
    } finally {
      wait?.cancel();
      lifecycle.dispose();
    }
  }

  /// How long an answer may take to arrive after the question has closed.
  static const _answerDelay = Duration(seconds: 1);

  /// The permission for something the user just chose: asks where it is still
  /// open.
  Future<LocationPermissionState> ensure() async {
    try {
      final state = await status();
      return state == LocationPermissionState.askable ? await request() : state;
    } on Exception {
      return LocationPermissionState.unknown;
    }
  }

  static LocationPermissionState _stateOf(LocationPermission permission) =>
      switch (permission) {
        LocationPermission.always ||
        LocationPermission.whileInUse => LocationPermissionState.granted,
        LocationPermission.denied => LocationPermissionState.askable,
        LocationPermission.deniedForever =>
          LocationPermissionState.systemSettingsOnly,
        LocationPermission.unableToDetermine => LocationPermissionState.unknown,
      };

  Future<void> openSystemSettings() => Geolocator.openAppSettings();
}

final locationPermissionServiceProvider = Provider<LocationPermissionService>(
  (ref) => LocationPermissionService(),
);

/// Re-read by invalidation after a request or a return from the system
/// settings; there is no permission-change event to listen to.
final locationPermissionProvider = FutureProvider<LocationPermissionState>(
  (ref) => ref.watch(locationPermissionServiceProvider).status(),
);
