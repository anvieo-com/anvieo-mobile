import 'dart:convert';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/features/pengajuan/cuti_list_page.dart';
import 'package:anvieo_mobile/features/pengajuan/leave_form_page.dart';
import 'package:anvieo_mobile/features/pengajuan/models/pengajuan_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Api implements HttpClientAdapter {
  /// Hari kerja yang dijawab server saat lama cuti dihitung.
  int leaveDays = 3;

  /// Pesan penolakan saat pengajuan dikirim.
  String? rejection;
  bool typesFail = false;
  final requests = <RequestOptions>[];

  static const _annual = {
    'id': 1, 'name': 'Cuti Tahunan', 'description': 'Hak cuti tahunan reguler', 'is_paid': true,
    'total_days': 12, 'used_days': 5, 'pending_days': 2, 'remaining_days': 5,
  };

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async {
    requests.add(options);
    final path = options.path;
    if (path.endsWith('/master/tipe-cuti')) {
      if (typesFail) return _reply(500, 'Server sibuk');
      return _reply(200, 'ok', [
        {'id': 9, 'name': 'Cuti Tanpa Gaji', 'is_paid': false, 'total_days': 0, 'used_days': 0, 'pending_days': 0, 'remaining_days': 0},
        {'id': 4, 'name': 'Cuti Menikah', 'is_paid': true, 'total_days': 3, 'used_days': 3, 'pending_days': 0, 'remaining_days': 0},
        {'id': 3, 'name': 'Cuti Melahirkan', 'is_paid': true, 'total_days': 90, 'used_days': 0, 'pending_days': 0, 'remaining_days': 90, 'blocked_reason': 'Jenis kelamin Anda belum diisi di data karyawan. Hubungi HR.'},
        {..._annual, 'year': options.queryParameters['year']},
      ]);
    }
    if (path.endsWith('/cuti/hitung')) {
      final allowed = leaveDays <= 5;
      return _reply(200, 'ok', {
        ..._annual,
        'leave_days': leaveDays,
        'allowed': allowed,
        'refusal': allowed ? null : 'Lama cuti $leaveDays hari melebihi sisa kuota Cuti Tahunan, yaitu 5 hari.',
      });
    }
    if (options.method == 'POST') {
      return rejection == null ? _reply(201, 'Pengajuan cuti berhasil dibuat', {'id': '7'}) : _reply(422, rejection!);
    }
    return _reply(200, 'ok', {
      'items': [
        {'id': '1', 'leave_type': 'Annual', 'start_date': '2026-12-28', 'end_date': '2026-12-30', 'total_days': 3, 'reason': 'Acara keluarga', 'status': 'pending', 'is_paid': true},
      ],
    });
  }

  ResponseBody _reply(int code, String message, [Object? data]) => ResponseBody.fromString(
        jsonEncode({'success': code < 300, 'code': code, 'message': message, 'data': data}),
        code,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

final _nextYear = DateTime.now().year + 1;
final _quota = LeaveQuota(name: 'Cuti Tahunan', year: _nextYear, total: 12, used: 5, pending: 2, remaining: 5);

void main() {
  late _Api api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    ApiClient.instance.dio.httpClientAdapter = api = _Api();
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

  Future<void> pickDate(WidgetTester tester, int field, int day) async {
    await tester.tap(find.byIcon(Icons.calendar_today_rounded).at(field));
    await settle(tester);
    await tester.tap(find.text('$day'));
    await tester.tap(find.text('OK'));
    await settle(tester);
  }

  Iterable<RequestOptions> sent() => api.requests.where((r) => r.method == 'POST');

  testWidgets('daftar cuti menampilkan jenis dan sisa kuota lebih dulu', (tester) async {
    await open(tester, const CutiListPage());
    expect(find.text('5 hari'), findsOneWidget);
    expect(find.text('Terpakai 5 dari 12 hari • 2 hari menunggu persetujuan'), findsOneWidget);
    expect(find.text('Habis'), findsOneWidget);
    expect(find.text('Belum diatur'), findsOneWidget);
    // Yang masih bisa diajukan berada paling atas.
    expect(tester.getTopLeft(find.text('Cuti Tahunan')).dy, lessThan(tester.getTopLeft(find.text('Cuti Tanpa Gaji')).dy));

    await tester.tap(find.text('Cuti Menikah'));
    await tester.tap(find.text('Cuti Tanpa Gaji'));
    expect(find.text('Belum bisa'), findsOneWidget);
    expect(find.text('Jenis kelamin Anda belum diisi di data karyawan. Hubungi HR.'), findsOneWidget);
    await tester.tap(find.text('Cuti Melahirkan'));
    await settle(tester);
    expect(find.byType(LeaveFormPage), findsNothing);
  });

  testWidgets('pilih jenis tahun ini, isi formulir, lalu terkirim', (tester) async {
    await open(tester, const CutiListPage());
    final now = DateTime.now();
    expect(find.textContaining('$_nextYear'), findsNothing);
    expect(api.requests.last.queryParameters['year'], now.year);
    await tester.tap(find.text('Cuti Tahunan'));
    await settle(tester);

    await tester.tap(find.text('Kirim Pengajuan'));
    await tester.pump();
    expect(find.text('Pilih tanggal'), findsNWidgets(2));
    expect(find.text('Isi alasan pengajuan'), findsOneWidget);
    expect(sent(), isEmpty);

    await pickDate(tester, 0, 11);
    await pickDate(tester, 1, 13);
    expect(find.text('Lama cuti 3 hari kerja. Sisa kuota setelah ini 2 hari.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Acara keluarga');
    await tester.tap(find.text('Kirim Pengajuan'));
    await settle(tester);
    final body = sent().single.data as Map;
    expect(body['leave_type'], 'Cuti Tahunan');
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    expect(body['start_date'], '$month-11');
    expect(body['end_date'], '$month-13');

    await settle(tester);
    expect(find.text('Acara keluarga'), findsOneWidget, reason: 'tab Pengajuan Saya dibuka dan dimuat');
    final before = api.requests.length;
    await tester.tap(find.text('Jenis Cuti'));
    await settle(tester);
    expect(api.requests.skip(before).single.path, endsWith('/master/tipe-cuti'), reason: 'sisa kuota dimuat ulang');
  });

  testWidgets('lebih dari sisa kuota tidak bisa dikirim', (tester) async {
    api.leaveDays = 8;
    await open(tester, LeaveFormPage(quota: _quota));
    await pickDate(tester, 0, 11);
    await pickDate(tester, 1, 20);
    expect(find.textContaining('melebihi sisa kuota'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Liburan');
    await tester.tap(find.text('Kirim Pengajuan'));
    await settle(tester);
    expect(sent(), isEmpty);

    api.leaveDays = 5;
    await pickDate(tester, 1, 15);
    expect(find.text('Lama cuti 5 hari kerja. Sisa kuota setelah ini 0 hari.'), findsOneWidget);
    await tester.tap(find.text('Kirim Pengajuan'));
    await settle(tester);
    expect(sent(), hasLength(1));
  });

  testWidgets('tanggal selesai dikosongkan bila mulai digeser melewatinya', (tester) async {
    await open(tester, LeaveFormPage(quota: _quota));
    await pickDate(tester, 0, 11);
    await pickDate(tester, 1, 13);
    await pickDate(tester, 0, 20);
    expect(find.textContaining('Lama cuti'), findsNothing);
    expect(find.text('13 Jan $_nextYear'), findsNothing);
  });

  testWidgets('penolakan server ditampilkan dan formulir tetap terbuka', (tester) async {
    api.rejection = 'Kuota Cuti Tahunan sudah habis.';
    await open(tester, LeaveFormPage(quota: _quota));
    await pickDate(tester, 0, 11);
    await pickDate(tester, 1, 13);
    await tester.enterText(find.byType(TextFormField), 'Acara');
    await tester.tap(find.text('Kirim Pengajuan'));
    await settle(tester);
    expect(find.text('Kuota Cuti Tahunan sudah habis.'), findsOneWidget);
    expect(find.byType(LeaveFormPage), findsOneWidget);
    expect(api.requests.last.path, endsWith('/cuti/hitung'));
  });

  testWidgets('kuota gagal dimuat bisa dicoba lagi', (tester) async {
    api.typesFail = true;
    await open(tester, const CutiListPage());
    expect(find.text('Server sibuk'), findsOneWidget);
    api.typesFail = false;
    await tester.tap(find.text('Coba lagi'));
    await settle(tester);
    expect(find.text('Cuti Tahunan'), findsOneWidget);
  });

  for (final (name, page) in <(String, Widget)>[
    ('daftar cuti', const CutiListPage()),
    ('formulir cuti', LeaveFormPage(quota: _quota)),
  ]) {
    testWidgets('$name muat di layar 320 px dengan huruf besar', (tester) async {
      await open(tester, page, size: const Size(320, 2400), textScale: 1.4);
      expect(tester.takeException(), isNull);
    });
  }
}
