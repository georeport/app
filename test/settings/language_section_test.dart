import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/app.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/language/app_language.dart';
import 'package:georeport/src/router.dart';
import 'package:georeport/src/terms/terms_acceptance.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/fake_terms_store.dart';
import '../helpers/no_documents.dart';

void main() {
  /// The settings of the whole app, on a device set to English.
  Future<void> openSettings(WidgetTester tester, AppLanguage initial) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          initialAppLanguageProvider.overrideWithValue(initial),
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(scriptedSession('a', []).connection),
          ),
          noDocuments,
          termsStoreProvider.overrideWithValue(FakeTermsStore(accepted: true)),
        ],
        child: const GeoreportApp(),
      ),
    );
    await tester.pumpAndSettle();
    router.push('/settings').ignore();
    await tester.pumpAndSettle();
    addTearDown(() => router.go('/'));
  }

  testWidgets('changes the language of the app at once and keeps it', (
    tester,
  ) async {
    await openSettings(tester, AppLanguage.device);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.text('Same as the device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();

    expect(find.text('設定'), findsOneWidget);
    expect(find.byType(SimpleDialog), findsNothing);
    expect(await AppLanguageStore().read(), AppLanguage.japanese);
  });

  testWidgets('goes back to the language of the device', (tester) async {
    await openSettings(tester, AppLanguage.japanese);
    expect(find.text('設定'), findsOneWidget);

    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('端末の設定に合わせる'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(await AppLanguageStore().read(), AppLanguage.device);
  });
}
