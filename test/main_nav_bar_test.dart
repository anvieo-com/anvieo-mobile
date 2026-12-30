import 'package:anvieo_mobile/features/main/widgets/main_nav_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<({List<int> pages, List<void> ai})> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double bottom = 34,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final taps = (pages: <int>[], ai: <void>[]);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          padding: EdgeInsets.only(bottom: bottom),
          viewPadding: EdgeInsets.only(bottom: bottom),
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          bottomNavigationBar: MainNavBar(currentIndex: 1, onSelect: taps.pages.add, onOpenAi: () => taps.ai.add(null)),
        ),
      ),
    ));
    return taps;
  }

  // Lepas layar supaya pengatur waktu kedipan Garda AI ikut berhenti.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('tiap menu membuka halamannya dan Garda AI bukan halaman', (tester) async {
    final taps = await open(tester);
    for (final label in ['Home', 'My KPI', 'Riwayat', 'Profil', 'Garda AI']) {
      await tester.tap(find.text(label));
    }
    expect(taps.pages, [0, 1, 3, 4]);
    expect(taps.ai, hasLength(1));
    expect(tester.getSemantics(find.text('My KPI')), isSemantics(isButton: true, isSelected: true));
    await close(tester);
  });

  testWidgets('tiga tombol Android tidak tertutup, garis gestur boleh didekati', (tester) async {
    for (final (inset, gap) in [(48.0, 48.0), (0.0, 8.0)]) {
      await open(tester, bottom: inset);
      expect(844 - tester.getBottomLeft(find.text('Home')).dy, greaterThanOrEqualTo(gap));
    }
    await open(tester);
    expect(844 - tester.getBottomLeft(find.text('Home')).dy, inInclusiveRange(14, 24));
    await close(tester);
  });

  for (final (name, size, bottom, scale) in [
    ('HP kecil', const Size(320, 568), 0.0, 1.0),
    ('HP kecil dengan huruf besar', const Size(320, 640), 48.0, 2.0),
    ('Android lebar', const Size(480, 1040), 24.0, 1.0),
    ('tablet', const Size(1280, 800), 24.0, 1.0),
  ]) {
    testWidgets('muat di $name', (tester) async {
      await open(tester, size: size, bottom: bottom, textScale: scale);
      expect(tester.takeException(), isNull);
      final items = find.byType(InkResponse);
      expect(items, findsNWidgets(5));
      for (final item in items.evaluate()) {
        expect(item.size!.height, greaterThanOrEqualTo(48));
        expect(item.size!.width, greaterThanOrEqualTo(48));
      }
      await close(tester);
    });
  }
}
