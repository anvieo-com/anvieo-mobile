import 'package:anvieo_mobile/features/absen/models/attendance_shift_model.dart';
import 'package:anvieo_mobile/features/absen/widgets/attendance_shift_card.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _morning = AttendanceShiftModel(
  idShift: 1,
  shiftName: 'Shift Pagi',
  checkInStart: '07:00',
  checkInFinish: '09:00',
  checkOutStart: '16:00',
  checkOutFinish: '19:00',
  breakStart: '',
  breakFinish: '',
  clockIn: '07:05',
  clockOut: '16:55',
);

const _evening = AttendanceShiftModel(
  idShift: 2,
  shiftName: 'Shift Sore',
  checkInStart: '14:00',
  checkInFinish: '15:00',
  checkOutStart: '22:00',
  checkOutFinish: '23:00',
  breakStart: '18:00',
  breakFinish: '18:30',
);

Future<void> _openCard(
  WidgetTester tester,
  List<AttendanceShiftModel> shifts, {
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: AttendanceShiftCard(shifts: shifts),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('Jam tetap terbaca dan jadwal istirahat kosong dijelaskan', (
    tester,
  ) async {
    await _openCard(tester, const [_morning]);

    expect(find.text('Jadwal istirahat belum diatur'), findsOneWidget);
    for (final time in ['07:05', '16:55']) {
      final clock = tester.widget<Text>(find.text(time).hitTestable());
      final badge = tester.widget<Container>(
        find
            .ancestor(of: find.text(time), matching: find.byType(Container))
            .first,
      );
      final background = (badge.decoration! as BoxDecoration).color!;
      final foregroundLuminance = clock.style!.color!.computeLuminance();
      final backgroundLuminance = background.computeLuminance();
      expect(clock.style!.fontSize, greaterThanOrEqualTo(13));
      expect(background.a, 1);
      expect(
        (foregroundLuminance + 0.05) / (backgroundLuminance + 0.05),
        greaterThan(4.5),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Carousel tetap muat dan bisa digeser dengan teks besar', (
    tester,
  ) async {
    await _openCard(tester, const [_evening, _morning], textScale: 2);

    final carousel = find.byType(PageView);
    Finder visibleText(String text) =>
        find.descendant(of: carousel, matching: find.text(text)).hitTestable();

    expect(visibleText('Istirahat 18:00 - 18:30'), findsOneWidget);
    expect(visibleText('--:--'), findsNWidgets(2));
    await tester.drag(carousel, const Offset(-240, 0));
    await tester.pumpAndSettle();

    expect(find.text('Shift 2 dari 2'), findsOneWidget);
    expect(visibleText('Jadwal istirahat belum diatur'), findsOneWidget);
    expect(visibleText('07:05'), findsOneWidget);
    expect(visibleText('16:55'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Timer tetap satu baris dan muat di kolom saat teks diperbesar', (
    tester,
  ) async {
    await _openCard(tester, const [_morning], textScale: 2);

    final timer = find.text('09:50:00');
    final text = tester.renderObject<RenderParagraph>(timer);
    final fit = find.ancestor(of: timer, matching: find.byType(FittedBox));
    final fitRect = tester.getRect(fit);

    expect(text.didExceedMaxLines, isFalse);
    expect(text.size.width, greaterThan(fitRect.width));
    expect(tester.getRect(timer).width, closeTo(fitRect.width, 0.01));
    expect(tester.getRect(timer).left, closeTo(fitRect.left, 0.01));
    expect(tester.takeException(), isNull);
  });
}
