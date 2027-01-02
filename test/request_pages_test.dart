import 'dart:convert';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/features/dashboard/dashboard_page.dart';
import 'package:anvieo_mobile/features/pengajuan/ijin_list_page.dart';
import 'package:anvieo_mobile/features/pengajuan/pengajuan_form_page.dart';
import 'package:anvieo_mobile/features/pengajuan/request_labels.dart';
import 'package:anvieo_mobile/features/pengajuan/widgets/request_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Api implements HttpClientAdapter {
  _Api(this.answer);

  Object? Function(RequestOptions) answer;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async {
    requests.add(options);
    final data = answer(options);
    return ResponseBody.fromString(
      jsonEncode({'success': data != null, 'code': 200, 'message': data == null ? 'Server sibuk' : 'ok', 'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _trip = IjinListPage(title: 'Daftar Dinas', permissionType: 'dinas', excludeTypes: [], formType: 'Dinas');

const _permits = {
  'items': [
    {'id': '1', 'permission_type': 'Early Out', 'date': '2026-12-28', 'reason': 'Ban bocor', 'status': 'pending', 'start_time': '08:00', 'end_time': '10:30', 'has_photo': true, 'created_at': '2026-12-28T00:12:00Z'},
    {'id': '2', 'permission_type': 'Dinas', 'date': '2026-12-27', 'reason': 'Rapat', 'status': 'approved'},
    {'id': '3', 'permission_type': 'Sakit', 'date': '2026-11-03', 'reason': 'Demam', 'status': 'rejected'},
  ],
};

/// PNG 1×1.
const _photo = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

const _kpi = {
  'year': 2026,
  'attendance': {'total_scheduled_days': 22, 'total_present': 19, 'total_late': 4, 'attendance_rate': 86.4, 'punctuality_rate': 78.9},
  'overtime': {'requests': 4, 'approved': 3, 'total_hours': 7.5},
  'integrity': {'outside_radius_count': 4, 'risk_level': 'medium'},
  'work_duration': {'total_hours': 152, 'avg_minutes_per_day': 480},
  'generated_at': '2026-12-30 03:12:00+00:00',
};

void main() {
  late _Api api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    ApiClient.instance.dio.httpClientAdapter = api = _Api((options) {
      final path = options.path;
      if (path.contains('kpi')) return _kpi;
      if (path.contains('tipe')) return const [];
      if (path.endsWith('/ijin/1')) return const {'id': '1', 'attachment_photo': _photo};
      return _permits;
    });
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester, Widget page, {Size size = const Size(375, 900), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(home: page));
    await settle(tester);
  }

  test('tanggal dan jenis ditulis dalam bahasa Indonesia', () {
    expect(requestDateRange('2026-12-28', '2026-12-30'), '28–30 Des 2026');
    expect(requestDateRange('2026-12-30', '2027-01-02'), '30 Des 2026 – 2 Jan 2027');
    expect(requestDateRange('2026-12-30', '2026-12-30'), '30 Des 2026');
    expect(permissionTypeLabel('early_out'), permissionTypeLabel('Early Out'));
    expect(leaveTypeLabel('Cuti Besar'), 'Cuti Besar');
    expect(requestFullDate('2027-01-02'), 'Sabtu, 2 Januari 2027');
    expect(requestDuration('08:00', '08:45'), '45 menit');
    expect(requestDuration('08:00:00', '10:00:00'), '2 jam');
    expect(requestDuration('22:00', '01:00'), isNull);
    expect(requestDuration('08:00', null), isNull);
    expect(requestTimestamp(''), isNull);
  });

  testWidgets('ijin dan dinas hanya menampilkan jenisnya sendiri', (tester) async {
    await open(tester, const IjinListPage());
    expect(find.text('Pulang Cepat'), findsOneWidget);
    expect(find.text('08:00–10:30 • 2 jam 30 menit'), findsOneWidget);
    expect(find.text('Menunggu keputusan'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Rapat'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await open(tester, _trip);
    expect(find.text('Rapat'), findsOneWidget);
    expect(find.text('Ban bocor'), findsNothing);
  });

  testWidgets('saringan status menyisakan pengajuan dengan status itu', (tester) async {
    await open(tester, const IjinListPage());
    final chips = find.byType(RequestStatusFilter);
    Future<void> choose(String label) async {
      final chip = find.descendant(of: chips, matching: find.text(label));
      await tester.ensureVisible(chip);
      await settle(tester);
      await tester.tap(chip);
      await settle(tester);
    }

    await choose('Ditolak');
    expect(find.text('Demam'), findsOneWidget);
    expect(find.text('Ban bocor'), findsNothing);

    await choose('Disetujui');
    expect(find.text('Tidak ada yang disetujui'), findsOneWidget);

    await choose('Semua');
    expect(find.text('Ban bocor'), findsOneWidget);
    expect(find.text('Demam'), findsOneWidget);
  });

  testWidgets('detail memuat rincian, foto bukti, dan riwayat', (tester) async {
    await open(tester, const IjinListPage(), size: const Size(375, 1400));
    expect(api.requests.where((r) => r.path.endsWith('/1')), isEmpty, reason: 'foto baru dimuat saat dibuka');
    await tester.tap(find.text('Pulang Cepat'));
    await settle(tester);
    expect(find.text('Menunggu persetujuan'), findsOneWidget);
    expect(find.text('Senin, 28 Desember 2026'), findsOneWidget);
    expect(find.text('2 jam 30 menit'), findsOneWidget);
    expect(find.text('Diajukan ${requestTimestamp('2026-12-28T00:12:00Z')}'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.byType(Image));
    await settle(tester);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Tutup'));
    await settle(tester);
    expect(find.text('Riwayat'), findsOneWidget);
  });

  testWidgets('foto yang gagal dimuat bisa dicoba lagi dan yang diputuskan tidak bisa dihapus', (tester) async {
    final answer = api.answer;
    api.answer = (options) => options.path.endsWith('/1') ? null : answer(options);
    await open(tester, const IjinListPage(), size: const Size(375, 1400));
    await tester.tap(find.text('Pulang Cepat'));
    await settle(tester);
    expect(find.text('Foto belum bisa dimuat'), findsOneWidget);
    api.answer = answer;
    await tester.tap(find.text('Coba lagi'));
    await settle(tester);
    expect(find.byType(Image), findsOneWidget);

    Navigator.pop(tester.element(find.text('Riwayat')));
    await settle(tester);
    await tester.tap(find.text('Demam'));
    await settle(tester);
    expect(find.text('Pengajuan ditolak'), findsOneWidget);
    expect(find.text('Foto bukti'), findsNothing);
    expect(find.text('Hapus'), findsNothing);
  });

  testWidgets('detail muat di layar 320 px dengan huruf besar', (tester) async {
    await open(tester, const IjinListPage(), size: const Size(320, 568), textScale: 1.4);
    await tester.tap(find.text('Pulang Cepat'));
    await settle(tester);
    expect(find.text('Hapus'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pengajuan yang menunggu bisa dihapus dari detail', (tester) async {
    await open(tester, const IjinListPage());
    await tester.tap(find.text('Pulang Cepat'));
    await settle(tester);
    await tester.tap(find.text('Hapus'));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
    await settle(tester);
    expect(api.requests.where((r) => r.method == 'DELETE').single.path, endsWith('/1'));
    expect(find.text('Pengajuan dihapus'), findsOneWidget);
  });

  testWidgets('daftar dimuat ulang setelah pengajuan terkirim', (tester) async {
    await open(tester, const IjinListPage());
    await tester.tap(find.text('Ajukan Ijin'));
    await settle(tester);
    final before = api.requests.length;
    Navigator.pop(tester.element(find.byType(PengajuanFormPage)), true);
    await settle(tester);
    expect(api.requests.skip(before).single.path, endsWith('/ijin'));
  });

  testWidgets('My KPI memakai tahun berjalan dan bisa ganti tahun', (tester) async {
    final year = DateTime.now().year;
    await open(tester, const DashboardPage());
    expect(api.requests.single.queryParameters['year'], year);
    expect(find.text('83,4'), findsOneWidget);
    expect(find.byTooltip('Kembali'), findsNothing);

    await tester.tap(find.text('$year'));
    await settle(tester);
    await tester.tap(find.text('Tahun ${year - 1}'));
    await settle(tester);
    expect(api.requests.last.queryParameters['year'], year - 1);
  });

  testWidgets('kosong dan gagal dimuat tampil dengan penjelasan', (tester) async {
    api.answer = (_) => const {'items': <Object>[]};
    await open(tester, _trip);
    expect(find.text('Belum ada pengajuan dinas'), findsOneWidget);

    api.answer = (_) => null;
    await tester.pumpWidget(const SizedBox());
    await open(tester, const DashboardPage());
    expect(find.text('Server sibuk'), findsOneWidget);
    api.answer = (_) => _kpi;
    await tester.tap(find.text('Coba lagi'));
    await settle(tester);
    expect(find.text('83,4'), findsOneWidget);
  });

  testWidgets('pilihan jenis ijin mengikuti master portal', (tester) async {
    var types = <Map<String, Object?>>[
      {'id': 1, 'code': 'pulang_awal', 'name': 'Pulang Awal', 'requires_photo': false},
      {'id': 2, 'code': 'nikah', 'name': 'Menikah', 'requires_photo': true},
    ];
    api.answer = (options) => options.path.contains('tipe') ? types : _permits;
    await open(tester, const PengajuanFormPage(type: 'Ijin'));
    await tester.tap(find.text('Pilih jenis'));
    await settle(tester);
    expect(find.text('Pulang Awal'), findsOneWidget);
    expect(find.text('Menikah'), findsOneWidget);
    expect(find.text('Wajib foto bukti'), findsOneWidget);
    expect(find.text('Terlambat'), findsNothing);

    await tester.tap(find.text('Pulang Awal'));
    await settle(tester);
    expect(find.text('15:00'), findsOneWidget);
    expect(find.textContaining('Foto Bukti'), findsNothing);

    // Isian foto hanya muncul untuk jenis yang mewajibkannya, dan hilang lagi.
    await tester.tap(find.text('Pulang Awal'));
    await settle(tester);
    await tester.tap(find.text('Menikah'));
    await settle(tester);
    expect(find.text('Foto Bukti (wajib)'), findsOneWidget);
    await tester.tap(find.text('Menikah'));
    await settle(tester);
    await tester.tap(find.text('Pulang Awal'));
    await settle(tester);
    expect(find.textContaining('Foto Bukti'), findsNothing);

    // Jenis dihapus dari master: halaman yang dibuka lagi tidak menampilkannya.
    types = [types.last];
    await tester.pumpWidget(const SizedBox());
    await open(tester, const PengajuanFormPage(type: 'Ijin'));
    await tester.tap(find.text('Pilih jenis'));
    await settle(tester);
    expect(find.text('Pulang Awal'), findsNothing);
    expect(find.text('Menikah'), findsOneWidget);
  });

  testWidgets('master kosong atau gagal tidak diganti daftar bawaan', (tester) async {
    await open(tester, const PengajuanFormPage(type: 'Ijin'));
    expect(find.text('Belum ada jenis ijin yang aktif. Hubungi HR.'), findsOneWidget);
    await tester.tap(find.text('Pilih jenis'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('Pilih Jenis Ijin'), findsNothing);

    api.answer = (_) => const [
          {'id': 1, 'code': 'lainnya', 'name': 'Lainnya', 'requires_photo': false},
        ];
    await tester.tap(find.text('Coba lagi'));
    await settle(tester);
    await tester.tap(find.text('Pilih jenis'));
    await settle(tester);
    expect(find.text('Lainnya'), findsOneWidget);
  });

  for (final (name, page) in <(String, Widget)>[
    ('ijin', const IjinListPage()),
    ('dinas', _trip),
    ('KPI', const DashboardPage()),
    ('formulir ijin', const PengajuanFormPage(type: 'Ijin')),
  ]) {
    testWidgets('$name muat di layar 320 px dengan huruf besar', (tester) async {
      await open(tester, page, size: const Size(320, 2400), textScale: 1.4);
      expect(tester.takeException(), isNull);
    });
  }
}
