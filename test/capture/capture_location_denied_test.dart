import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/models/bundle.dart';
import 'package:georeport/src/api/models/project_schema.dart';
import 'package:georeport/src/capture/capture_defaults.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/capture/capture_providers.dart';
import 'package:georeport/src/features/capture/capture_screen.dart';
import 'package:georeport/src/features/issues/issues_store.dart';
import 'package:georeport/src/issues/issues_state.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

void main() {
  /// What the plugin tells after a permanent denial: iOS in the check, Android
  /// only as the answer to the question.
  const denials = {
    'iOS': {'checkPermission': LocationPermission.deniedForever},
    'Android': {
      'checkPermission': LocationPermission.denied,
      'requestPermission': LocationPermission.deniedForever,
    },
  };

  for (final MapEntry(key: platform, value: answers) in denials.entries) {
    testWidgets('"My location" says when the app may not use the location, '
        'on $platform', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/geolocator'),
        (call) async => answers[call.method]?.index,
      );
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            connectionManagerProvider.overrideWith(
              () => FakeConnectionManager(scriptedSession('a', []).connection),
            ),
            issuesProvider.overrideWith(_Issues.new),
            lastProjectProvider.overrideWith((ref) async => null),
            lastTrackerProvider.overrideWith((ref, id) async => null),
            projectSchemaProvider.overrideWith(
              (ref, id) async => const ProjectSchema(
                trackers: [SchemaTracker(id: 1, name: 'Problem')],
                customFields: [],
                writable: {},
              ),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: CaptureScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('My location'));
      await tester.pumpAndSettle();

      expect(
        find.text('The app is not allowed to use your location.'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(SnackBarAction, 'System settings'),
        findsOneWidget,
      );

      // The message does not cover the step controls.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Step 3 of 5'), findsOneWidget);
    });
  }
}

class _Issues extends IssuesNotifier {
  @override
  Future<IssuesState> build() async => const IssuesState(
    byId: {},
    projects: [
      BundleProject(
        id: 4,
        identifier: 'roads',
        name: 'Roads',
        hasBoundary: false,
      ),
    ],
    cursor: 'c1',
  );
}
