import 'package:anvieo_mobile/features/absen/pages/checkin_selfie_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final (isCheckOut, label) in [(true, 'Batal check-out'), (false, 'Batal check-in')]) {
    testWidgets('tombol $label kembali tanpa mengirim foto', (tester) async {
      Object? result = 'belum kembali';
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.push<String>(
                context,
                MaterialPageRoute(
                  builder: (_) => CheckinSelfiePage(
                    isCheckOut: isCheckOut,
                    shiftName: 'Shift Pagi',
                    locationName: 'Lokasi uji dengan nama yang sangat panjang sekali',
                    workHours: '08:00 - 17:00',
                  ),
                ),
              );
            },
            child: const Text('Buka'),
          ),
        ),
      ));
      await tester.tap(find.text('Buka'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(CheckinSelfiePage), findsOneWidget);

      // Ketukan ganda tidak boleh ikut menutup halaman di bawahnya.
      await tester.tap(find.byTooltip(label));
      await tester.tap(find.byTooltip(label), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(CheckinSelfiePage), findsNothing);
      expect(find.text('Buka'), findsOneWidget);
      expect(result, isNull);
    });
  }
}
