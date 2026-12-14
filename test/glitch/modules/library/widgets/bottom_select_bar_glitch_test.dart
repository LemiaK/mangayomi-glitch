import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/widgets/bottom_select_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

void main() {
  const systemBar = 48.0;

  // As the main screen and the library nest them.
  Future<int> pumpAndTap(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(bottom: systemBar)
      ..viewPadding = const FakeViewPadding(bottom: systemBar);
    addTearDown(tester.view.reset);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          extendBody: true,
          body: Scaffold(
            bottomNavigationBar: BottomSelectBar(
              isVisible: true,
              actions: [
                for (final label in ['책장', '읽음', '안 읽음', '소스 이전', '삭제'])
                  BottomSelectButton(
                    icon: const Icon(Symbols.label_rounded),
                    label: label,
                    onPressed: () => taps++,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('책장'));
    return taps;
  }

  testWidgets('the selection bar stays above the system navigation bar', (
    tester,
  ) async {
    expect(await pumpAndTap(tester), 1);
    expect(
      tester.getRect(find.byType(IconButton).first).bottom,
      lessThanOrEqualTo(800 - systemBar),
    );
    expect(tester.getRect(find.byType(BottomSelectBar)).bottom, 800);
  });

  testWidgets('its labels fit with larger text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpAndTap(tester);
    expect(tester.takeException(), isNull);
  });
}
