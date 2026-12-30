import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/settings/location_permission.dart';
import 'package:georeport/src/features/settings/location_sharing_section.dart';
import 'package:georeport/src/features/settings/location_unavailable.dart';
import 'package:georeport/src/features/settings/permissions_section.dart';
import 'package:georeport/src/location/location_sharing_preference.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

void main() {
  const denied = 'The app is not allowed to use your location.';
  const failed = 'Could not get your location.';
  final settings = find.widgetWithText(SnackBarAction, 'System settings');

  Future<void> pump(
    WidgetTester tester,
    Widget body, {
    _FakePermission? permission,
    _FakePreference? preference,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(
              scriptedSession(
                'a',
                [],
                features: {'user_location_publish': true},
              ).connection,
            ),
          ),
          if (permission != null)
            locationPermissionServiceProvider.overrideWithValue(permission),
          if (preference != null)
            locationSharingPreferenceProvider.overrideWithValue(preference),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: body)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the message', () {
    Future<void> show(WidgetTester tester, _FakePermission permission) async {
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showLocationUnavailable(
              ScaffoldMessenger.of(context),
              AppLocalizations.of(context),
              permission,
              permission.state,
            ),
            child: const Text('show'),
          ),
        ),
      );
      await tester.tap(find.text('show'));
      await tester.pumpAndSettle();
    }

    testWidgets('leads to the system settings where only they help', (
      tester,
    ) async {
      final permission = _FakePermission(
        LocationPermissionState.systemSettingsOnly,
      );
      await show(tester, permission);

      expect(find.text(denied), findsOneWidget);
      await tester.tap(settings);
      expect(permission.settingsOpened, 1);
    });

    testWidgets('goes away by itself, also with the button', (tester) async {
      await show(
        tester,
        _FakePermission(LocationPermissionState.systemSettingsOnly),
      );
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();

      expect(find.text(denied), findsNothing);
    });

    testWidgets('has no button while the app can ask again', (tester) async {
      await show(tester, _FakePermission(LocationPermissionState.askable));

      expect(find.text(denied), findsOneWidget);
      expect(settings, findsNothing);
    });

    testWidgets('does not blame the permission when it is there', (
      tester,
    ) async {
      await show(tester, _FakePermission(LocationPermissionState.granted));

      expect(find.text(failed), findsOneWidget);
      expect(find.text(denied), findsNothing);
      expect(settings, findsNothing);
    });
  });

  group('the sharing switch', () {
    testWidgets('stays off without the permission and says why', (
      tester,
    ) async {
      final preference = _FakePreference();
      await pump(
        tester,
        const LocationSharingSection(),
        permission: _FakePermission(LocationPermissionState.systemSettingsOnly),
        preference: preference,
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(preference.enabled, isFalse);
      expect(find.text(denied), findsOneWidget);
      expect(settings, findsOneWidget);
    });

    testWidgets('leads to the system settings after a permanent denial on '
        'Android', (tester) async {
      final preference = _FakePreference();
      await pump(
        tester,
        const LocationSharingSection(),
        permission: _FakePermission(
          LocationPermissionState.askable,
          answer: LocationPermissionState.systemSettingsOnly,
        ),
        preference: preference,
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(preference.enabled, isFalse);
      expect(find.text(denied), findsOneWidget);
      expect(settings, findsOneWidget);
    });

    testWidgets('turns on when the question is answered with yes', (
      tester,
    ) async {
      final preference = _FakePreference();
      await pump(
        tester,
        const LocationSharingSection(),
        permission: _FakePermission(
          LocationPermissionState.askable,
          answer: LocationPermissionState.granted,
        ),
        preference: preference,
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(preference.enabled, isTrue);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('turns on without a message when it is allowed', (
      tester,
    ) async {
      final preference = _FakePreference();
      await pump(
        tester,
        const LocationSharingSection(),
        permission: _FakePermission(LocationPermissionState.granted),
        preference: preference,
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(preference.enabled, isTrue);
      expect(find.byType(SnackBar), findsNothing);
    });
  });

  testWidgets('"Allow" leads to the system settings after a permanent denial '
      'on Android', (tester) async {
    await pump(
      tester,
      const PermissionsSection(),
      permission: _FakePermission(
        LocationPermissionState.askable,
        answer: LocationPermissionState.systemSettingsOnly,
      ),
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(find.text(denied), findsOneWidget);
    expect(settings, findsOneWidget);
  });
}

class _FakePermission extends LocationPermissionService {
  _FakePermission(this.state, {this.answer});

  final LocationPermissionState state;

  /// What asking returns. Android tells only here that the permission is
  /// permanently denied; [status] stays askable.
  final LocationPermissionState? answer;
  int settingsOpened = 0;

  @override
  Future<LocationPermissionState> status() async => state;

  @override
  Future<LocationPermissionState> request() async => answer ?? state;

  @override
  Future<void> openSystemSettings() async => settingsOpened++;
}

class _FakePreference implements LocationSharingPreference {
  bool enabled = false;

  @override
  Future<bool> isEnabled(String connectionId) async => enabled;

  @override
  Future<void> setEnabled(String connectionId, {required bool enabled}) async =>
      this.enabled = enabled;

  @override
  Future<void> clear(String connectionId) async => enabled = false;
}
