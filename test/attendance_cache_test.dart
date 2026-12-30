import 'dart:convert';
import 'dart:io';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/database/attendance_database.dart';
import 'package:anvieo_mobile/core/services/attendance_service.dart';
import 'package:anvieo_mobile/features/absen/absen_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Server tiruan dengan bentuk respons `/attendance/today` dan `/history`.
class _FakeServer implements HttpClientAdapter {
  List<Map<String, dynamic>> today = [];
  List<Map<String, dynamic>> history = [];
  Map<String, int> faceAnomalyCounts = {};
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (offline) {
      throw DioException.connectionError(requestOptions: options, reason: 'offline');
    }
    Object data = {'items': <Object>[]};
    if (options.path.endsWith('/attendance/today')) {
      data = {'employee_id': 'emp-1', 'today_date': _day(0), 'shifts_today': today};
    } else if (options.path.endsWith('/attendance/history')) {
      data = history;
    }
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'code': 200,
        'message': 'ok',
        'data': data,
        if (options.queryParameters['include_face_anomalies'] == true)
          'meta': {'face_anomaly_counts': faceAnomalyCounts},
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Tanggal hari ini digeser [offset] hari.
String _day(int offset) {
  final now = DateTime.now();
  return _iso(DateTime(now.year, now.month, now.day + offset));
}

Map<String, dynamic> _item(String? id, String date, {String? clockIn, String? clockOut, int shiftId = 1}) => {
      'id': id,
      'attendance_date': date,
      'employee_timezone': 'Asia/Makassar',
      'shift': {
        'id': shiftId,
        'name': 'Shift Pagi',
        'code': 'PG',
        'start_time': '07:00',
        'end_time': '15:00',
        'break_start': '11:00',
        'break_end': '12:00',
      },
      'clock_in': clockIn,
      'clock_out': clockOut,
      'clock_in_address': clockIn == null ? null : 'Agnia Guesthouse Balikpapan',
      'clock_out_address': clockOut == null ? null : 'Agnia Guesthouse Balikpapan',
      'status': clockIn == null ? 'pending' : 'present',
      'is_late': clockIn != null,
      'is_early': clockOut != null,
      'work_duration_min': clockOut == null ? null : 465,
      'is_clocked_in': clockIn != null,
      'is_clocked_out': clockOut != null,
    };

/// Tabel seperti yang dibuat aplikasi versi 1 dan 2.
Future<void> _createOldDatabase(int version) async {
  final path = p.join(await getDatabasesPath(), 'attendance.db');
  final db = await openDatabase(
    path,
    version: version,
    onCreate: (db, _) async {
      await db.execute('''
        CREATE TABLE attendance_records (
          id TEXT PRIMARY KEY, employee_id TEXT NOT NULL, shift_id INTEGER,
          attendance_date TEXT NOT NULL, clock_in TEXT, clock_out TEXT,
          clock_in_address TEXT, clock_out_address TEXT, break_start TEXT,
          break_end TEXT, break_record TEXT, status TEXT DEFAULT 'pending',
          is_late INTEGER DEFAULT 0, late_minutes INTEGER DEFAULT 0,
          early_out INTEGER DEFAULT 0, early_out_minutes INTEGER DEFAULT 0,
          work_minutes INTEGER DEFAULT 0, is_day_off INTEGER DEFAULT 0,
          created_at TEXT, updated_at TEXT${version >= 2 ? ', payload TEXT' : ''}
        )
      ''');
      await db.execute('CREATE TABLE attendance_meta (key TEXT PRIMARY KEY, value TEXT)');
    },
  );
  await db.insert('attendance_records', {
    'id': 'lama',
    'employee_id': 'emp-1',
    'attendance_date': '2026-11-05',
    'clock_in': '2026-11-05T07:01:00+08:00',
  });
  await db.insert('attendance_meta', {'key': 'is_day_off', 'value': 'true'});
  await db.close();
}

void main() {
  late Directory databaseDir;
  late _FakeServer server;

  setUp(() async {
    databaseDir = await Directory.systemTemp.createTemp('anvieo_test_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(databaseDir.path);
    FlutterSecureStorage.setMockInitialValues({});
    server = _FakeServer();
    ApiClient.instance.dio.httpClientAdapter = server;
  });

  tearDown(() async {
    await AttendanceDatabase.close();
    await databaseDir.delete(recursive: true);
  });

  Future<void> loadHistory([int from = -3, int to = 0]) =>
      attendanceService.getAttendanceHistory(_day(from), _day(to));

  Future<List<Map<String, dynamic>>> recordsOn(String date) async {
    final d = DateTime.parse(date);
    return (await AttendanceDatabase.getAttendanceMapByMonth(d.year, d.month))[date] ?? [];
  }

  for (final version in [1, 2]) {
    test('Database versi $version terbuka, datanya utuh, dan bisa ditulisi', () async {
      await _createOldDatabase(version);

      final old = (await AttendanceDatabase.getAttendanceMapByMonth(2026, 11))['2026-11-05'];
      expect(old!.single['id'], 'lama');
      expect(old.single['clock_in'], '2026-11-05T07:01:00+08:00');
      expect(await AttendanceDatabase.getMeta('is_day_off'), 'true');

      server.today = [_item('a1', _day(0), clockIn: '${_day(0)}T07:20:00+08:00')];
      await attendanceService.getTodayAttendance();
      expect(await AttendanceDatabase.getTodayAllShifts(), hasLength(1));
    });
  }

  test('Absensi hari ini tersimpan lengkap dan terbaca lagi setelah aplikasi dibuka ulang', () async {
    server.today = [
      _item('a1', _day(0), clockIn: '${_day(0)}T07:20:00+08:00', clockOut: '${_day(0)}T15:05:00+08:00'),
    ];
    await attendanceService.getTodayAttendance();
    await AttendanceDatabase.close();

    final row = (await AttendanceDatabase.getTodayAllShifts()).single;
    expect(row['is_early'], 1);
    expect(row['is_clocked_in'], 1);
    expect(row['is_clocked_out'], 1);
    expect(row['work_minutes'], 465);
    final record = AttendanceDatabase.dbRowToRecord(row);
    expect(record['shift']['name'], 'Shift Pagi');
    expect(record['employee_timezone'], 'Asia/Makassar');
  });

  test('Riwayat mengganti isi rentangnya: jadwal basi hilang, hari di luar rentang tetap', () async {
    await AttendanceDatabase.saveHistoryAttendance(
      [
        {'id': 'sched-1', 'employee_id': '', 'attendance_date': _day(-1), 'status': 'pending'},
        {'id': 'luar', 'employee_id': '', 'attendance_date': _day(-10), 'status': 'present'},
      ],
      startDate: _day(-10),
      endDate: _day(-1),
    );
    server.history = [_item('a1', _day(-1), clockIn: '${_day(-1)}T07:20:00+08:00')];
    await loadHistory();

    expect((await recordsOn(_day(-1))).map((r) => r['id']), ['a1']);
    expect(await recordsOn(_day(-10)), hasLength(1));

    server.history = [];
    await loadHistory();
    expect(await recordsOn(_day(-1)), isEmpty);
  });

  test('Memuat riwayat tidak mengurangi data hari ini, termasuk shift malam kemarin', () async {
    final night = _item('malam', _day(-1), clockIn: '${_day(-1)}T22:00:00+08:00');
    server.today = [night, _item(null, _day(0), shiftId: 2)];
    server.history = [Map.of(night)..remove('employee_timezone')];
    await attendanceService.getTodayAttendance();
    await loadHistory();

    final today = (await AttendanceDatabase.getTodayAllShifts()).map(AttendanceDatabase.dbRowToRecord).toList();
    expect(today, hasLength(2));
    expect(today.first['id'], 'malam');
    expect(today.first['employee_timezone'], 'Asia/Makassar');
    // Di kalender tercatat pada tanggal masuknya, bukan hari ini.
    expect((await recordsOn(_day(-1))).single['id'], 'malam');
  });

  test('Kegagalan simpan tercatat di log dan respons API tetap diterima', () async {
    await AttendanceDatabase.getMeta('x');
    final db = await openDatabase(p.join(databaseDir.path, 'attendance.db'));
    await db.execute('DROP TABLE attendance_records');

    final logs = <String>[];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = original);

    server.today = [_item('a1', _day(0))];
    server.history = [_item('a1', _day(0))];
    expect((await attendanceService.getTodayAttendance()).success, isTrue);
    await loadHistory();
    debugPrint = original;

    final failures = logs.where((l) => l.startsWith('[ABSENSI] Gagal menyimpan')).toList();
    expect(failures, hasLength(2));
    expect(failures.first, contains('hari ini'));
    expect(failures.last, contains('riwayat'));
  });

  group('AbsenPage', () {
    Future<void> openPage(WidgetTester tester, [Widget page = const AbsenPage()]) async {
      // Lebar: huruf font tes berbentuk kotak, jauh lebih lebar dari aslinya.
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: page));
      for (var i = 0; i < 50 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    testWidgets('Menampilkan selfie yang ditolak meski belum ada catatan masuk', (tester) async {
      server.faceAnomalyCounts = {_day(0): 2};
      await openPage(tester);
      expect(find.text('2 percobaan selfie ditolak Garda'), findsOneWidget);
      expect(find.text('Sedang Bekerja'), findsNothing);
    });

    testWidgets('Tab yang dibuka lagi memuat absen yang dilakukan dari Beranda', (tester) async {
      final tab = ValueNotifier(1);
      addTearDown(tab.dispose);
      server.today = [_item(null, _day(0))];
      await openPage(
        tester,
        ValueListenableBuilder(
          valueListenable: tab,
          builder: (_, index, _) => IndexedStack(index: index, children: const [SizedBox(), AbsenPage()]),
        ),
      );
      expect(find.text('Pending'), findsOneWidget);

      tab.value = 0;
      await tester.pump();
      final now = DateTime.now();
      server.today = [_item('a1', _day(0), clockIn: DateTime(now.year, now.month, now.day, 7, 20).toIso8601String())];
      tab.value = 1;
      await tester.pump();
      for (var i = 0; i < 50 && find.text('Pending').evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.text('Sedang Bekerja'), findsOneWidget);
      expect(find.text('Pending'), findsNothing);
    });

    testWidgets('Menampilkan absensi hari ini dan tanggal lain, juga saat offline', (tester) async {
      // Hari lain di bulan yang sama; kalender hanya menampilkan satu bulan.
      final now = DateTime.now();
      final other = DateTime(now.year, now.month, now.day == 1 ? 2 : 1);
      server.today = [_item('a1', _day(0), clockIn: DateTime(now.year, now.month, now.day, 7, 20).toIso8601String())];
      server.history = [
        _item('a2', _iso(other),
            clockIn: DateTime(other.year, other.month, other.day, 7, 35).toIso8601String(),
            clockOut: DateTime(other.year, other.month, other.day, 15, 20).toIso8601String()),
      ];

      for (final offline in [false, true]) {
        server.offline = offline;
        await tester.pumpWidget(const SizedBox());
        await openPage(tester);

        expect(find.text('1 Shift Hari Ini'), findsOneWidget);
        expect(find.text('Shift Pagi'), findsOneWidget);
        expect(find.text('07:20'), findsOneWidget);
        expect(find.text('Sedang Bekerja'), findsOneWidget);
        expect(find.text('Istirahat: 11:00 – 12:00'), findsOneWidget);

        await tester.tap(find.text('${other.day}').first);
        await tester.pump();
        expect(find.text('07:35'), findsOneWidget);
        expect(find.text('15:20'), findsOneWidget);
        expect(find.text('Kerja: 7j 45m'), findsOneWidget);
        expect(find.text('Terlambat'), findsOneWidget);
        expect(find.text('Pulang cepat'), findsOneWidget);
        expect(find.text('Selesai'), findsOneWidget);
      }
    });
  });
}
