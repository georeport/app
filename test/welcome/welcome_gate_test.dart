import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/features/settings/location_permission.dart';
import 'package:georeport/src/features/welcome/welcome_gate.dart';
import 'package:georeport/src/terms/terms_acceptance.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_terms_store.dart';

void main() {
  late _FakeLocation location;

  setUp(() => location = _FakeLocation(LocationPermissionState.askable));

  Future<void> pump(
    WidgetTester tester,
    FakeTermsStore store, {
    String language = 'en',
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        retry: (_, _) => null,
        overrides: [
          termsStoreProvider.overrideWithValue(store),
          locationPermissionServiceProvider.overrideWithValue(location),
        ],
        child: MaterialApp(
          locale: Locale(language),
          theme: georeportLightTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          // Above the navigator, as in the app.
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale,
            child: WelcomeGate(child: child!),
          ),
          home: const Scaffold(body: Text('the app')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final accept = find.text('Accept the terms of use');
  final app = find.text('the app');

  testWidgets('the app stays covered until the terms are accepted', (
    tester,
  ) async {
    final store = FakeTermsStore();
    await pump(tester, store);
    expect(accept, findsOneWidget);
    expect(app, findsNothing);
    expect(store.version, 0);

    await tester.tap(accept);
    await tester.pumpAndSettle();

    expect(store.version, currentTermsVersion);
    expect(app, findsNothing);
    expect(find.text('How your location is used'), findsOneWidget);
  });

  testWidgets('the location step has one button, which asks the system', (
    tester,
  ) async {
    await pump(tester, FakeTermsStore());
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.bySubtype<ButtonStyleButton>(), findsOneWidget);
    expect(location.requests, 0);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(location.requests, 1);
    expect(app, findsOneWidget);
  });

  testWidgets('a failing system question does not block the app', (
    tester,
  ) async {
    location = _FakeLocation(LocationPermissionState.askable, fails: true);
    await pump(tester, FakeTermsStore());
    await tester.tap(accept);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(location.requests, 1);
    expect(app, findsOneWidget);
  });

  testWidgets('a question that is never answered can be asked again', (
    tester,
  ) async {
    location = _FakeLocation(LocationPermissionState.askable, hangs: true);
    await pump(tester, FakeTermsStore());
    await tester.tap(accept);
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Continue');
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).enabled, isFalse);

    // The system's question covers the app, then goes away.
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    location.hangs = false;
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(location.requests, 2);
    expect(app, findsOneWidget);
  });

  for (final decided in [
    LocationPermissionState.granted,
    LocationPermissionState.systemSettingsOnly,
    LocationPermissionState.unknown,
  ]) {
    testWidgets('no location step when it is ${decided.name}', (tester) async {
      location = _FakeLocation(decided);
      await pump(tester, FakeTermsStore());
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(app, findsOneWidget);
    });
  }

  testWidgets('accepted terms never show again', (tester) async {
    await pump(tester, FakeTermsStore(accepted: true));
    expect(app, findsOneWidget);
    expect(accept, findsNothing);
  });

  testWidgets('older accepted terms are asked for again', (tester) async {
    await pump(tester, FakeTermsStore()..version = currentTermsVersion - 1);
    expect(accept, findsOneWidget);
  });

  testWidgets('broken storage asks, but does not lock anyone out', (
    tester,
  ) async {
    location = _FakeLocation(LocationPermissionState.granted);
    await pump(tester, FakeTermsStore(broken: true));
    expect(app, findsNothing);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(app, findsOneWidget);
  });

  for (final language in ['en', 'ja']) {
    testWidgets('fits a small phone with large text ($language)', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, FakeTermsStore(), language: language, textScale: 2);
      expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _FakeLocation extends LocationPermissionService {
  _FakeLocation(this.state, {this.fails = false, this.hangs = false});

  final LocationPermissionState state;
  final bool fails;
  bool hangs;
  int requests = 0;

  @override
  Future<LocationPermissionState> status() async => state;

  @override
  Future<LocationPermissionState> request() async {
    requests++;
    if (hangs) {
      await Completer<void>().future;
    }
    if (fails) {
      throw Exception('no answer');
    }
    return state;
  }
}
