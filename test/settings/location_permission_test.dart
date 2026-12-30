import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:georeport/src/features/settings/location_permission.dart';

void main() {
  late Completer<LocationPermission> answer;
  const current = LocationPermission.denied;

  /// Asks, with a plugin that answers when [answer] completes.
  List<LocationPermissionState> ask(WidgetTester tester) {
    answer = Completer();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async => switch (call.method) {
        'checkPermission' => current.index,
        'requestPermission' => (await answer.future).index,
        _ => null,
      },
    );
    final results = <LocationPermissionState>[];
    unawaited(LocationPermissionService().request().then(results.add));
    return results;
  }

  void show(WidgetTester tester) =>
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  void close(WidgetTester tester) =>
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

  testWidgets('returns the answer, also when it comes after the question '
      'closed', (tester) async {
    final results = ask(tester);
    show(tester);
    close(tester);
    await tester.pump(const Duration(milliseconds: 500));
    answer.complete(LocationPermission.deniedForever);
    await tester.pumpAndSettle();

    expect(results, [LocationPermissionState.systemSettingsOnly]);
  });

  testWidgets('ends when the question closes without an answer', (
    tester,
  ) async {
    final results = ask(tester);
    show(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(results, isEmpty, reason: 'the question is still open');

    close(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(results, [LocationPermissionState.askable]);
  });

  testWidgets('keeps waiting when the question comes back', (tester) async {
    final results = ask(tester);
    show(tester);
    close(tester);
    await tester.pump(const Duration(milliseconds: 500));
    show(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(results, isEmpty);

    answer.complete(LocationPermission.whileInUse);
    await tester.pumpAndSettle();
    expect(results, [LocationPermissionState.granted]);
  });
}
