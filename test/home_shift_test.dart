import 'dart:convert';
import 'dart:io';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/database/attendance_database.dart';
import 'package:anvieo_mobile/features/absen/widgets/attendance_shift_card.dart';
import 'package:anvieo_mobile/features/home/home_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Server tiruan: `/attendance/today` menjawab [today], sisanya daftar kosong.
class _FakeServer implements HttpClientAdapter {
  Map<String, dynamic> today = {};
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
    final data = options.path.endsWith('/attendance/today') ? today : {'items': <Object>[]};
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'code': 200, 'message': 'ok', 'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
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

  Future<void> openHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: HomePage()));
    for (var i = 0; i < 100 && find.byType(AttendanceShiftCard).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.byType(AttendanceShiftCard), findsOneWidget);
  }

  final scheduled = {
    'shifts_today': [
      {
        'id': null,
        'employee_timezone': 'Asia/Makassar',
        'shift': {'id': 1, 'name': 'Shift Pagi', 'code': 'PG', 'start_time': '07:00', 'end_time': '15:00'},
        'clock_in': null,
        'clock_out': null,
        'status': 'pending',
      },
    ],
  };

  testWidgets('Shift terjadwal tampil sebelum absen, juga saat offline', (tester) async {
    server.today = scheduled;
    for (final offline in [false, true]) {
      server.offline = offline;
      await tester.pumpWidget(const SizedBox());
      await openHome(tester);
      expect(find.textContaining('Shift Pagi'), findsWidgets, reason: 'offline=$offline');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Kartu kosong membedakan libur, tanpa jadwal, dan gagal memuat', (tester) async {
    for (final (today, offline, text) in [
      ({'shifts_today': <Object>[], 'is_day_off': false}, true, 'Jadwal shift belum bisa dimuat'),
      ({'shifts_today': <Object>[], 'is_day_off': false}, false, 'Tidak ada jadwal shift untuk hari ini'),
      ({'shifts_today': <Object>[], 'is_day_off': true}, false, 'Hari Libur'),
    ]) {
      server
        ..today = today
        ..offline = offline;
      await tester.pumpWidget(const SizedBox());
      await openHome(tester);
      expect(find.text(text), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });
}
