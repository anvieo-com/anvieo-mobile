import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/database/user_database.dart';
import 'package:anvieo_mobile/core/services/attendance_service.dart';
import 'package:anvieo_mobile/core/services/branch_service.dart';
import 'package:anvieo_mobile/features/absen/pages/checkin_map_page.dart';
import 'package:anvieo_mobile/features/home/widgets/branch_picker_sheet.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _home = {'id': 'bpn', 'nama': 'Balikpapan', 'alamat': 'Jl. A', 'is_home': true, 'can_attend': true, 'valid_until': null};
const _jkt = {'id': 'jkt', 'nama': 'Jakarta', 'is_home': false, 'can_attend': true, 'valid_until': '2027-01-05'};
const _dps = {'id': 'dps', 'nama': 'Denpasar', 'is_home': false, 'can_attend': false, 'valid_until': null};

Map<String, dynamic> _access(String active, [List<Map<String, dynamic>> branches = const [_home, _jkt, _dps]]) => {
      'role': {'id': 'r1', 'nama': 'Supervisor Area'},
      'active_branch_id': active,
      'branches': branches,
    };

Map<String, dynamic> _login(Map<String, dynamic> access) => {
      'user_id': 7,
      'employee_id': 'e1',
      'emp_number': 'HK-001',
      'name': 'Budi',
      'username': 'budi',
      'tenant_schema': 'tenant_a',
      'cabang': {'id': 'bpn', 'nama': 'Balikpapan'},
      ...access,
    };

class _FakeServer implements HttpClientAdapter {
  /// Jawaban per "METODE /akhiran-alamat": (kode, isi).
  final replies = <String, (int, Map<String, dynamic>)>{};
  final bodies = <String, dynamic>{};

  /// Bila diisi, GET /auth/branches menunggu ini selesai.
  Completer<void>? holdList;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async {
    final key = '${options.method} ${options.path.split('/api/v1').last}';
    bodies[key] = options.data;
    if (key == 'GET /auth/branches') await holdList?.future;
    final reply = replies[key];
    if (reply == null) throw const SocketException('mati');
    return ResponseBody.fromString(jsonEncode(reply.$2), reply.$1, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  void ok(String key, Object data) => replies[key] = (200, {'success': true, 'code': 200, 'message': 'ok', 'data': data});
  void reject(String key, int code, String message) =>
      replies[key] = (code, {'success': false, 'code': code, 'message': message, 'data': null});

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late _FakeServer server;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('anvieo_wilayah_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);

    // Database versi 4 milik aplikasi yang sudah terpasang, lengkap dengan isinya.
    final old = await databaseFactory.openDatabase(
      join(dir.path, 'anvieo_user.db'),
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE mst_user (
            id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL, employee_id TEXT NOT NULL,
            emp_number TEXT NOT NULL, name TEXT NOT NULL, username TEXT NOT NULL, tenant_schema TEXT NOT NULL,
            is_activated INTEGER NOT NULL DEFAULT 0, is_registered INTEGER NOT NULL DEFAULT 0,
            face_registered INTEGER NOT NULL DEFAULT 0, device_bound INTEGER NOT NULL DEFAULT 0,
            unit_bisnis TEXT, cabang TEXT, wilayah TEXT, gudang TEXT, avatar TEXT,
            login_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
            updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime')))'''),
      ),
    );
    await old.insert('mst_user', {
      'user_id': 7, 'employee_id': 'e1', 'emp_number': 'HK-001', 'name': 'Budi', 'username': 'budi',
      'tenant_schema': 'tenant_a', 'face_registered': 1, 'avatar': 'foto', 'cabang': '{"id":"bpn","nama":"Balikpapan"}',
    });
    await old.close();
  });

  tearDownAll(() => dir.delete(recursive: true));

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    server = _FakeServer();
    ApiClient.instance.dio.httpClientAdapter = server;
  });

  // Harus pertama: membuka database versi 4 di atas.
  test('naik ke versi 5 mempertahankan sesi dan foto', () async {
    final user = (await UserDatabase.getUser())!;
    expect(await (await UserDatabase.database).getVersion(), 5);
    expect([user['name'], user['face_registered'], user['avatar'], user['cabang']['nama']], ['Budi', true, 'foto', 'Balikpapan']);
    final access = await branchService.load();
    expect([access.active, access.canSwitch], [null, false]);
    // Server lama belum mengirim fitur: menu tampil seperti semula, persetujuan tidak.
    expect([access.can(AppFeature.leave), access.can(AppFeature.approval)], [true, false]);
  });

  test('login menyimpan role dan wilayah; server lama tanpa wilayah tetap jalan', () async {
    await UserDatabase.saveLoginData(_login(_access('jkt')));
    final access = await branchService.load();
    expect([access.roleNama, access.active?.nama, access.canSwitch], ['Supervisor Area', 'Jakarta', true]);
    expect(access.active!.validUntil, DateTime(2027, 1, 5));

    await UserDatabase.saveLoginData(_login({}));
    expect((await branchService.load()).branches, isEmpty);
    expect((await UserDatabase.getUser())!['cabang']['nama'], 'Balikpapan');
  });

  test('pindah wilayah baru tersimpan setelah disetujui server', () async {
    await UserDatabase.saveLoginData(_login(_access('bpn')));

    server.reject('PUT /auth/active-branch', 403, 'Anda tidak punya akses ke wilayah ini.');
    var res = await branchService.switchTo('jkt');
    expect([res.success, res.code, res.message], [false, 403, 'Anda tidak punya akses ke wilayah ini.']);
    expect((await branchService.load()).activeId, 'bpn');

    server.replies.clear(); // tanpa jaringan
    res = await branchService.switchTo('jkt');
    expect(res.success, isFalse);
    expect(res.message, contains('koneksi'));
    expect((await branchService.load()).activeId, 'bpn');

    server.ok('PUT /auth/active-branch', _access('jkt'));
    res = await branchService.switchTo('jkt');
    expect(res.data!.active!.nama, 'Jakarta');
    expect(server.bodies['PUT /auth/active-branch'], {'branch_id': 'jkt'});
    expect((await UserDatabase.getUser())!['active_branch_id'], 'jkt');
    expect(branchService.activeBranchId.value, 'jkt');

    // Tersimpan di berkas, bukan hanya di memori: koneksi baru membaca pilihan yang sama.
    final reopened = await databaseFactory.openDatabase(
      join(dir.path, 'anvieo_user.db'),
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    expect((await reopened.query('mst_user')).single['active_branch_id'], 'jkt');
    await reopened.close();
  });

  test('daftar yang diminta sebelum pindah tidak menimpa pilihan baru', () async {
    await UserDatabase.saveLoginData(_login(_access('bpn')));
    server
      ..ok('GET /auth/branches', _access('bpn'))
      ..ok('PUT /auth/active-branch', _access('jkt'))
      ..holdList = Completer<void>();
    final slow = branchService.refresh();
    await branchService.switchTo('jkt');
    server.holdList!.complete();
    await slow;
    expect((await branchService.load()).activeId, 'jkt');
  });

  test('akses yang dicabut kembali ke lokasi utama setelah disegarkan', () async {
    await UserDatabase.saveLoginData(_login(_access('jkt')));
    server.ok('GET /auth/branches', _access('bpn', [_home]));
    final res = await branchService.refresh();
    expect([res.data!.active!.nama, res.data!.canSwitch], ['Balikpapan', false]);
  });

  test('keterangan tempat absen', () {
    final view = BranchAccess.fromMap(_access('dps'));
    expect(view.attendanceNote('bpn', locked: false), 'Denpasar hanya untuk dilihat. Absen tetap di Balikpapan.');
    final jkt = BranchAccess.fromMap(_access('jkt'));
    expect(jkt.attendanceNote('jkt', locked: true), isNull);
    expect(jkt.attendanceNote('bpn', locked: true), contains('masih berjalan di Balikpapan'));
    expect(jkt.attendanceNote('hilang', locked: true), contains('tempat Anda masuk'));
    expect(jkt.attendanceNote(null, locked: false), isNull);
    expect(const BranchAccess().attendanceNote('bpn', locked: true), isNull);
  });

  test('titik absen membawa wilayahnya, dan penolakan server ditampilkan apa adanya', () async {
    final json = {'id': '1', 'name': 'Hotel', 'lat': -1.25, 'lng': 116.9};
    expect(AbsenLocation.fromJson({...json, 'branch_id': 'jkt'}).branchId, 'jkt');
    expect(AbsenLocation.fromJson(json).branchId, isNull);

    server.reject('GET /attendance/locations', 403, 'Akses ditutup admin.');
    expect((await attendanceService.getAttendanceLocations()).message, 'Akses ditutup admin.');
  });

  group('lembar pilihan', () {
    Future<BranchAccess?> Function() open(WidgetTester tester, {bool running = false}) {
      BranchAccess? result;
      return () async {
        await tester.runAsync(() => UserDatabase.saveLoginData(_login(_access('bpn'))));
        await tester.pumpWidget(MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await BranchPickerSheet.show(
                context,
                access: BranchAccess.fromMap(_access('bpn')),
                hasOpenAttendance: running,
              ),
              child: const Text('buka'),
            ),
          ),
        ));
        await tester.tap(find.text('buka'));
        await _settle(tester);
        return result;
      };
    }

    testWidgets('memilih wilayah menutup lembar dan menyimpannya', (tester) async {
      server
        ..ok('GET /auth/branches', _access('bpn'))
        ..ok('PUT /auth/active-branch', _access('jkt'));
      await open(tester, running: true)();
      expect(find.text('Lokasi utama'), findsOneWidget);
      expect(find.text('Hanya melihat'), findsOneWidget);
      expect(find.text('Sampai 5 Jan 2027'), findsOneWidget);
      expect(find.textContaining('belum absen pulang'), findsOneWidget);

      await tester.tap(find.text('Jakarta'));
      await _settle(tester);
      expect(find.text('Pilih Wilayah'), findsNothing);
      final saved = await tester.runAsync(branchService.load);
      expect(saved!.activeId, 'jkt');
    });

    testWidgets('ditolak: lembar tetap terbuka dengan pesan dan daftar terbaru', (tester) async {
      server
        ..ok('GET /auth/branches', _access('bpn', [_home, _dps]))
        ..reject('PUT /auth/active-branch', 403, 'Anda tidak punya akses ke wilayah ini.')
        ..holdList = Completer<void>();
      await open(tester)();
      expect(find.textContaining('belum absen pulang'), findsNothing);
      await tester.tap(find.text('Jakarta'));
      server.holdList!.complete();
      await _settle(tester);
      expect(find.text('Anda tidak punya akses ke wilayah ini.'), findsOneWidget);
      expect(find.text('Jakarta'), findsNothing);
      expect(find.text('Denpasar'), findsOneWidget);
    });
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}
