import 'dart:convert';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/features/dashboard/dashboard_page.dart';
import 'package:anvieo_mobile/features/pengajuan/cuti_list_page.dart';
import 'package:anvieo_mobile/features/pengajuan/ijin_list_page.dart';
import 'package:anvieo_mobile/features/pengajuan/pengajuan_form_page.dart';
import 'package:anvieo_mobile/features/pengajuan/request_labels.dart';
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
    {'id': '1', 'permission_type': 'Early Out', 'date': '2026-12-28', 'reason': 'Ban bocor', 'status': 'pending', 'start_time': '08:00', 'end_time': '10:00', 'has_photo': true},
    {'id': '2', 'permission_type': 'Dinas', 'date': '2026-12-27', 'reason': 'Rapat', 'status': 'approved'},
  ],
};

const _leaves = {
  'items': [
    {'id': '1', 'leave_type': 'Annual', 'start_date': '2026-12-28', 'end_date': '2026-12-30', 'total_days': 3, 'reason': 'Acara keluarga di luar kota bersama orang tua dan saudara', 'status': 'pending', 'is_paid': true},
  ],
};

const _balance = {
  'items': [
    {'total_days': 12, 'used_days': 3, 'carry_forward_days': 2, 'carry_forward_used': 1, 'remaining_days': 10},
  ],
};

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
      if (path.contains('balance')) return _balance;
      if (path.contains('kpi')) return _kpi;
      if (path.contains('tipe')) return const [];
      return path.contains('cuti') ? _leaves : _permits;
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
  });

  testWidgets('ijin dan dinas hanya menampilkan jenisnya sendiri', (tester) async {
    await open(tester, const IjinListPage());
    expect(find.text('Pulang Cepat'), findsOneWidget);
    expect(find.text('28 Des 2026 • 08:00–10:00'), findsOneWidget);
    expect(find.text('Rapat'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await open(tester, _trip);
    expect(find.text('27 Des 2026'), findsOneWidget);
    expect(find.text('Ban bocor'), findsNothing);
  });

  testWidgets('pengajuan yang menunggu bisa dihapus dari detail', (tester) async {
    await open(tester, const CutiListPage());
    await tester.tap(find.text('Cuti Tahunan'));
    await settle(tester);
    await tester.tap(find.text('Hapus Pengajuan'));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
    await settle(tester);
    expect(api.requests.where((r) => r.method == 'DELETE').single.path, endsWith('/1'));
    expect(find.text('Pengajuan dihapus'), findsOneWidget);
  });

  testWidgets('daftar dimuat ulang setelah pengajuan terkirim', (tester) async {
    await open(tester, const CutiListPage());
    await tester.tap(find.text('Ajukan Cuti'));
    await settle(tester);
    final before = api.requests.length;
    Navigator.pop(tester.element(find.byType(PengajuanFormPage)), true);
    await settle(tester);
    expect(api.requests.skip(before).single.path, endsWith('/cuti'));
  });

  testWidgets('formulir cuti menandai isian kosong dan mengirim kode aslinya', (tester) async {
    await open(tester, const PengajuanFormPage(type: 'Cuti'));
    // 12 + 2 sisa tahun lalu, terpakai 3 + 1.
    expect(find.text('14 hari'), findsOneWidget);
    expect(find.text('10 hari'), findsOneWidget);
    expect(find.text('Pilih jenis pengajuan'), findsNothing);

    await tester.tap(find.text('Kirim Pengajuan'));
    await tester.pump();
    expect(find.text('Pilih jenis pengajuan'), findsOneWidget);
    expect(find.text('Isi alasan pengajuan'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);

    await tester.tap(find.text('Pilih jenis'));
    await settle(tester);
    await tester.tap(find.text('Cuti Tahunan'));
    await settle(tester);
    expect(find.text('Pilih jenis pengajuan'), findsNothing);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byIcon(Icons.calendar_today_rounded).at(i));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
    }
    expect(find.text('Lama cuti 1 hari'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Acara keluarga');
    await tester.tap(find.text('Kirim Pengajuan'));
    await settle(tester);
    final sent = api.requests.singleWhere((r) => r.method == 'POST').data as Map;
    expect(sent['leave_type'], 'Annual');
    expect(sent['start_date'], matches(r'^\d{4}-\d{2}-\d{2}$'));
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
    ('cuti', const CutiListPage()),
    ('KPI', const DashboardPage()),
    ('formulir ijin', const PengajuanFormPage(type: 'Ijin')),
    ('formulir cuti', const PengajuanFormPage(type: 'Cuti')),
  ]) {
    testWidgets('$name muat di layar 320 px dengan huruf besar', (tester) async {
      await open(tester, page, size: const Size(320, 2400), textScale: 1.4);
      expect(tester.takeException(), isNull);
    });
  }
}
