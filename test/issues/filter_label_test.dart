import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/models/current_user.dart';
import 'package:georeport/src/capture/queue/upload_queue.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/issues/issues_store.dart';
import 'package:georeport/src/features/issues/issues_view.dart';
import 'package:georeport/src/issues/issues_state.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

void main() {
  // The width of a label only means something with the real fonts.
  setUpAll(() async {
    for (final family in ['IBMPlexSans', 'IBMPlexSansJP']) {
      final loader = FontLoader(family);
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        loader.addFont(rootBundle.load('fonts/$family-$weight.ttf'));
      }
      await loader.load();
    }
  });

  for (final language in ['en', 'ja']) {
    testWidgets('the filter labels stay on one line on the map ($language)', (
      tester,
    ) async {
      // A narrow phone: 360 wide, as many Android phones are.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);

      final session = scriptedSession(
        'a',
        [],
        currentUser: const CurrentUser(id: 1, displayName: 'Aoi Mori'),
      );
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            connectionManagerProvider.overrideWith(
              () => FakeConnectionManager(session.connection),
            ),
            issuesProvider.overrideWith(_NoIssues.new),
            activeOutboxEntriesProvider.overrideWithValue(const []),
          ],
          child: MaterialApp(
            locale: Locale(language),
            theme: georeportLightTheme,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: IssuesView(mode: IssuesViewMode.map)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      // The map itself needs a device; only the row above it matters here.
      expect(tester.takeException(), isUnsupportedError);

      final l10n = lookupAppLocalizations(Locale(language));
      for (final label in [
        l10n.myWorkFilterToday,
        l10n.myWorkFilterMine,
        l10n.myWorkFilterAll,
      ]) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        final lines = paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: label.length),
            )
            .map((box) => box.top.round())
            .toSet();
        expect(lines, hasLength(1), reason: '"$label" breaks into lines');
      }
    });
  }
}

class _NoIssues extends IssuesNotifier {
  @override
  Future<IssuesState> build() async =>
      const IssuesState(byId: {}, projects: [], cursor: '');
}
