import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/auth/oauth_flow.dart';
import 'package:georeport/src/auth/sign_in_page.dart';
import 'package:georeport/src/auth/token_endpoint.dart';
import 'package:georeport/src/connections/connection.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/connect/saved_connections_list.dart';
import 'package:georeport/src/features/home/scope_drift_card.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

const _connection = Connection(
  id: 'a',
  label: 'City of Example',
  baseUrl: 'https://a.example.org',
  authKind: ConnectionAuthKind.oauth,
);

class _Manager extends FakeConnectionManager {
  _Manager(this.problem) : super(scriptedSession('a', const []).connection);

  final SignInProblem problem;

  @override
  Future<void> reauthenticateOAuth(
    String connectionId, {
    String? newAddress,
  }) async => throw OAuthFlowException('', problem: problem);
}

/// Signing in again from the two places that do not lock the screen.
void main() {
  Future<void> pump(WidgetTester tester, SignInProblem problem, Widget child) =>
      tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          retry: (_, _) => null,
          overrides: [
            connectionManagerProvider.overrideWith(() => _Manager(problem)),
            scopeDriftPromptProvider.overrideWith((ref) async => ['log_time']),
            oauthFlowProvider.overrideWithValue(
              OAuthFlow(page: BrowserSignInPage()),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: child),
          ),
        ),
      );

  for (final (problem, message) in [
    (SignInProblem.cancelled, findsNothing),
    (SignInProblem.timedOut, findsOneWidget),
  ]) {
    testWidgets('a saved server: ${problem.name}', (tester) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await pump(
        tester,
        problem,
        const SavedConnectionsList(connections: [_connection]),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.connectReauthAction));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), message);
    });

    testWidgets('the card about new permissions: ${problem.name}', (
      tester,
    ) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      await pump(tester, problem, const ScopeDriftCard());
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ScopeDriftCard)),
      );
      await container.read(connectionManagerProvider.future);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.connectReauthAction));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), message);
    });
  }
}
