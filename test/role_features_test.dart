import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/database/user_database.dart';
import 'package:anvieo_mobile/core/routes/app_routes.dart';
import 'package:anvieo_mobile/core/services/branch_service.dart';
import 'package:anvieo_mobile/features/approval/approval_page.dart';
import 'package:anvieo_mobile/features/home/all_menus_page.dart';
import 'package:anvieo_mobile/features/main/main_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _cuti = {
  'id': 'c1', 'kind': 'cuti', 'title': 'Annual', 'employee_name': 'Budi', 'emp_number': 'HK-002',
  'start_date': '2027-01-04', 'end_date': '2027-01-08', 'total_days': 5, 'reason': 'Pulang kampung',
  'has_attachment': false, 'step': 1, 'total_steps': 2,
};
const _ijin = {
  'id': 'i1', 'kind': 'ijin', 'title': 'Sakit', 'employee_name': 'Sari', 'emp_number': 'HK-003',
  'start_date': '2027-01-05', 'end_date': '2027-01-05', 'start_time': '08:00', 'end_time': '12:00',
  'reason': 'Demam', 'has_attachment': true,
};

class _Server implements HttpClientAdapter {
  final replies = <String, (int, Object?)>{};
  final sent = <String, dynamic>{};

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async {
    final key = '${options.method} ${options.path.split('/api/v1').last}';
    sent[key] = options.data;
    final (code, data) = replies[key] ?? (throw SocketException(key));
    return ResponseBody.fromString(
      jsonEncode({'success': code == 200, 'code': code, 'message': code == 200 ? 'Pengajuan diproses.' : data, 'data': code == 200 ? data : null}),
      code,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _login(Map<String, bool>? features) => {
      'user_id': 7, 'employee_id': 'e1', 'emp_number': 'HK-001', 'name': 'Rina', 'username': 'rina', 'tenant_schema': 'tenant_a',
      'features': ?features,
    };

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late Directory dir;
  late _Server server;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('anvieo_role_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);
  });
  tearDownAll(() => dir.delete(recursive: true));
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    server = _Server();
    ApiClient.instance.dio.httpClientAdapter = server;
  });

  test('fitur role tersimpan di SQLite dan mengikuti perubahan dari server', () async {
    await UserDatabase.saveLoginData(_login({'leave': true, 'kpi': false, 'approval': true}));
    var access = await branchService.load();
    expect([access.can('leave'), access.can('kpi'), access.can('approval')], [true, false, true]);

    server.replies['GET /auth/branches'] = (200, {'branches': [], 'features': {'leave': false, 'kpi': true, 'approval': false}});
    await branchService.refresh();
    access = await branchService.load();
    expect([access.can('leave'), access.can('kpi'), access.can('approval')], [false, true, false]);
    expect(branchService.access.value.can('kpi'), isTrue);
  });

  testWidgets('menu yang ditutup role tidak tampil', (tester) async {
    await tester.runAsync(() async {
      await UserDatabase.saveLoginData(_login({'attendance': true, 'permit': false, 'leave': true, 'kpi': false, 'approval': true}));
      await branchService.load();
    });
    await tester.pumpWidget(const MaterialApp(home: AllMenusPage()));
    for (final label in ['Absen', 'Titik Absen', 'Cuti', 'Persetujuan']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    for (final label in ['Ijin', 'Dinas', 'My KPI']) {
      expect(find.text(label), findsNothing, reason: label);
    }
  });

  testWidgets('beranda dan tab bawah mengikuti role, juga saat fiturnya baru ditutup', (tester) async {
    tester.view.physicalSize = const Size(2400, 2532);
    tester.view.devicePixelRatio = 3; // lebar 800: huruf tes Flutter jauh lebih lebar daripada huruf aplikasi
    addTearDown(tester.view.reset);
    await tester.runAsync(() => UserDatabase.saveLoginData(
        _login({'attendance': true, 'kpi': true, 'leave': false, 'permit': false, 'announcements': false, 'approval': true})));
    server.replies['GET /approvals'] = (200, {'items': [_cuti, _ijin], 'total': 2});
    await tester.pumpWidget(MaterialApp(navigatorObservers: [appRouteObserver], home: const MainPage()));
    await _settle(tester);
    expect([find.text('Riwayat').evaluate().length, find.text('Profil').evaluate().length], [1, 1]);
    expect(find.text('Persetujuan'), findsOneWidget);
    expect(find.text('2'), findsWidgets); // angka pengajuan yang menunggu
    for (final hidden in ['Cuti', 'Ijin', 'Perizinan', 'Pengumuman']) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
    expect(server.sent.keys.where((k) => k.contains('/pengajuan') || k.contains('/announcements')), isEmpty);

    await tester.tap(find.text('Riwayat'));
    await _settle(tester);
    await tester.runAsync(() async {
      await UserDatabase.saveLoginData(_login({'attendance': false, 'kpi': false, 'leave': true, 'approval': false}));
      await branchService.load();
    });
    await _settle(tester);
    expect([find.text('Riwayat').evaluate().length, find.text('My KPI').evaluate().length], [0, 0]);
    expect(tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar)).currentIndex, 0);
  });

  group('persetujuan', () {
    Future<void> open(WidgetTester tester, List<Object> items) async {
      server.replies['GET /approvals'] = (200, {'items': items, 'total': items.length});
      await tester.pumpWidget(const MaterialApp(home: ApprovalPage()));
      await _settle(tester);
    }

    testWidgets('menyetujui mengirim keputusan lalu memuat ulang daftar', (tester) async {
      await open(tester, [_cuti, _ijin]);
      expect(find.text('4 Jan 2027 – 8 Jan 2027 · 5 hari kerja'), findsOneWidget);
      expect(find.text('5 Jan 2027 · 08:00–12:00'), findsOneWidget);

      await tester.tap(find.text('Budi'));
      await _settle(tester);
      expect(find.text('Pulang kampung'), findsOneWidget);
      expect(find.text('Langkah 1 dari 2'), findsOneWidget);
      expect(find.text('Lihat lampiran'), findsNothing);

      server.replies['POST /approvals/cuti/c1/decision'] = (200, {'status': 'pending'});
      server.replies['GET /approvals'] = (200, {'items': [_ijin], 'total': 1});
      await tester.tap(find.text('Setujui'));
      await _settle(tester);
      expect(server.sent['POST /approvals/cuti/c1/decision'], {'action': 'approve'});
      expect([find.text('Budi').evaluate().length, find.text('Sari').evaluate().length], [0, 1]);
      expect(find.text('Pengajuan diproses.'), findsOneWidget);
    });

    testWidgets('menolak harus dikonfirmasi', (tester) async {
      await open(tester, [_ijin]);
      await tester.tap(find.text('Sari'));
      await _settle(tester);
      expect(find.text('Lihat lampiran'), findsOneWidget);
      await tester.tap(find.text('Tolak'));
      await _settle(tester);
      await tester.tap(find.text('Batal'));
      await _settle(tester);
      expect(server.sent.keys, isNot(contains('POST /approvals/ijin/i1/decision')));

      server.replies['POST /approvals/ijin/i1/decision'] = (200, {'status': 'rejected'});
      await tester.tap(find.text('Tolak'));
      await _settle(tester);
      await tester.tap(find.text('Tolak pengajuan'));
      await _settle(tester);
      expect(server.sent['POST /approvals/ijin/i1/decision'], {'action': 'reject'});
    });

    testWidgets('kuota kurang tetap di lembar; sudah diputuskan orang lain menutupnya', (tester) async {
      await open(tester, [_cuti]);
      await tester.tap(find.text('Budi'));
      await _settle(tester);
      server.replies['POST /approvals/cuti/c1/decision'] = (422, 'Kuota cuti tidak mencukupi. Sisa 2 hari.');
      await tester.tap(find.text('Setujui'));
      await _settle(tester);
      expect(find.text('Kuota cuti tidak mencukupi. Sisa 2 hari.'), findsOneWidget);
      expect(find.text('Setujui'), findsOneWidget);

      server.replies['POST /approvals/cuti/c1/decision'] = (409, 'Pengajuan ini sudah diputuskan atau dibatalkan.');
      server.replies['GET /approvals'] = (200, {'items': [], 'total': 0});
      await tester.tap(find.text('Setujui'));
      await _settle(tester);
      expect(find.text('Setujui'), findsNothing);
      expect(find.textContaining('Tidak ada pengajuan'), findsOneWidget);
    });

    testWidgets('fitur yang ditutup menampilkan pesan server', (tester) async {
      server.replies['GET /approvals'] = (403, 'Role Anda tidak punya akses ke fitur Persetujuan.');
      await tester.pumpWidget(const MaterialApp(home: ApprovalPage()));
      await _settle(tester);
      expect(find.text('Role Anda tidak punya akses ke fitur Persetujuan.'), findsOneWidget);
    });
  });
}
