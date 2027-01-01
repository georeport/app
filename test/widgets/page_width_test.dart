import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/widgets/page_width.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Size size, {
    EdgeInsets? padding,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PageListView(
            padding: padding,
            children: [
              for (var i = 0; i < 40; i++)
                SizedBox(key: ValueKey(i), height: 50),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('a phone uses its whole width', (tester) async {
    await show(tester, const Size(390, 844));
    expect(
      tester.getRect(find.byKey(const ValueKey(0))),
      const Rect.fromLTWH(0, 0, 390, 50),
    );
  });

  testWidgets(
    'on a tablet the content is in the middle, and the space beside it scrolls',
    (tester) async {
      await show(
        tester,
        const Size(1366, 1024),
        padding: const EdgeInsets.all(16),
      );
      expect(
        tester.getRect(find.byKey(const ValueKey(0))),
        const Rect.fromLTWH(339, 16, 688, 50),
      );
      await tester.dragFrom(const Offset(40, 800), const Offset(0, -300));
      await tester.pump();
      expect(
        tester.getTopLeft(find.byKey(const ValueKey(7))).dy,
        lessThan(100),
      );
    },
  );

  testWidgets('no wider for a phone with a camera at the side', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(852, 393);
    tester.view.padding = const FakeViewPadding(left: 59, right: 59);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PageListView(
            children: [
              ListTile(
                title: SizedBox(
                  key: Key('row'),
                  width: double.infinity,
                  height: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // 66 beside the page and 16 of the row, not the 59 of the camera on top.
    expect(tester.getTopLeft(find.byKey(const Key('row'))).dx, 82);
  });
}
