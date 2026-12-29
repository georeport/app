import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/auth/oauth_config.dart';
import 'package:georeport/src/auth/oauth_flow.dart';
import 'package:georeport/src/auth/sign_in_page.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/home/scope_drift_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/fake_connection_manager.dart';

/// Signs in with the real flow, which then waits for the page.
class _Manager extends FakeConnectionManager {
  _Manager() : super(scriptedSession('a', const []).connection);

  @override
  Future<void> reauthenticateOAuth(String connectionId, {String? newAddress}) =>
      ref
          .read(oauthFlowProvider)
          .authorize(
            const OAuthConfig(
              authorizeUrl: 'https://redmine.example.org/oauth/authorize',
              tokenUrl: 'https://redmine.example.org/oauth/token',
              clientId: 'mobile',
              redirectUri: 'georeport://oauth/callback',
              scopes: ['view_issues'],
            ),
          );
}

void main() {
  late AppLocalizations l10n;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  /// The card, with the browser page open and unanswered.
  Future<void> pumpWaiting(WidgetTester tester) async {
    // With a callback, because cancelling without one ends outside the clock
    // of this test.
    final links = StreamController<Uri>(onCancel: () async {});
    addTearDown(links.close);
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          connectionManagerProvider.overrideWith(_Manager.new),
          scopeDriftPromptProvider.overrideWith((ref) async => ['log_time']),
          oauthFlowProvider.overrideWithValue(
            OAuthFlow(
              page: BrowserSignInPage(
                openUrl: (_) async => true,
                callbackLinks: () => links.stream,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ScopeDriftCard()),
        ),
      ),
    );
    await ProviderScope.containerOf(tester.element(find.byType(ScopeDriftCard)))
        .read(connectionManagerProvider.future);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.connectReauthAction));
    await tester.pumpAndSettle();
    expect(find.text(l10n.connectSignInWaiting), findsOneWidget);
  }

  for (final button in ['Cancel', 'Not now']) {
    testWidgets('"$button" ends a sign-in that waits, without a message', (
      tester,
    ) async {
      await pumpWaiting(tester);
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(find.text(l10n.connectSignInWaiting), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('a screen reader announces only what the app waits for', (
    tester,
  ) async {
    await pumpWaiting(tester);
    expect(
      tester.getSemantics(find.text(l10n.connectSignInWaiting)),
      isSemantics(label: l10n.connectSignInWaiting, isLiveRegion: true),
    );
    // Nothing may wait when the test ends.
    await tester.tap(find.text(l10n.cancelButton));
    await tester.pumpAndSettle();
  });
}
