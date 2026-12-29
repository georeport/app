import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/auth/oauth_flow.dart';
import 'package:georeport/src/auth/sign_in_page.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/connection_sessions.dart';
import 'package:georeport/src/features/connect/connect_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_secret_store.dart';
import '../helpers/no_documents.dart';
import '../helpers/scripted_adapter.dart';

const _capabilities = ScriptedReply(200, {
  'oauth': {
    'clients': {
      'mobile': {
        'client_id': 'mobile',
        'redirect_uris': ['georeport://oauth/callback'],
        'scopes': ['view_issues'],
      },
    },
  },
});

void main() {
  testWidgets('coming back without signing in leaves a way out', (
    tester,
  ) async {
    // With a callback, because cancelling without one ends outside the clock
    // of this test.
    final links = StreamController<Uri>(onCancel: () async {});
    addTearDown(links.close);
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          secretStoreProvider.overrideWithValue(InMemorySecretStore()),
          noDocuments,
          clientFactoryProvider.overrideWithValue(
            (baseUrl, {auth}) => GttSyncClient(
              baseUrl: baseUrl,
              dio: Dio(BaseOptions(baseUrl: baseUrl))
                ..httpClientAdapter = ScriptedAdapter(const [_capabilities]),
            ),
          ),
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
          home: ConnectScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'https://redmine.example.org',
    );
    await tester.pump();
    await tester.tap(find.text(l10n.connectContinueButton));
    await tester.pumpAndSettle();
    expect(find.text(l10n.cancelButton), findsNothing);

    final signIn = find.widgetWithText(FilledButton, l10n.connectSignInButton);
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(signIn).enabled, isFalse);
    expect(find.text(l10n.connectSignInWaiting), findsOneWidget);

    await tester.ensureVisible(find.text(l10n.cancelButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancelButton));
    await tester.pumpAndSettle();

    expect(tester.widget<FilledButton>(signIn).enabled, isTrue);
    expect(find.text(l10n.connectSignInWaiting), findsNothing);
    expect(
      find.text(l10n.connectFailed(l10n.errorSignInIncomplete)),
      findsNothing,
      reason: 'who cancels needs no message about it',
    );
  });
}
