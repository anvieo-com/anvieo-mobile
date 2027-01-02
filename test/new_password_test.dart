import 'dart:convert';
import 'dart:io';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/database/user_database.dart';
import 'package:anvieo_mobile/features/auth/forgot_password_page.dart';
import 'package:anvieo_mobile/features/auth/login_page.dart';
import 'package:anvieo_mobile/features/auth/new_password_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _temporary = 'sementara-uji';

/// Akun yang baru direset: hanya ganti password yang diterima.
class _FakeServer implements HttpClientAdapter {
  String password = _temporary;
  bool mustChange = true;
  String? changeToken;
  int rejectedChange = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = options.data is Map ? options.data as Map : const {};
    if (options.path.endsWith('/auth/login')) {
      if (body['password'] != password) return _reply(401, 'Password salah.');
      return _reply(200, 'ok', {
        'user_id': 1,
        'employee_id': 'emp-1',
        'emp_number': '1001',
        'name': 'Siti Rahma',
        'username': '1001',
        'tenant_schema': 'tenant_a',
        'is_activated': true,
        'is_registered': true,
        'face_registered': true,
        'device_bound': true,
        'must_change_password': mustChange,
        'token': {
          'access_token': mustChange ? 'akses-sementara' : 'akses-baru',
          'refresh_token': 'refresh-uji',
        },
      });
    }
    if (options.path.endsWith('/auth/change-password')) {
      changeToken = options.headers['Authorization'] as String?;
      if (rejectedChange > 0) {
        rejectedChange--;
        return _reply(400, 'Ditolak server.');
      }
      password = body['new_password'] as String;
      mustChange = false;
      return _reply(200, 'ok');
    }
    return _reply(200, 'ok');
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

void main() {
  late Directory dir;
  late _FakeServer server;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('anvieo_test_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);
  });

  tearDownAll(() => dir.delete(recursive: true));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await UserDatabase.clearAll();
    server = _FakeServer();
    ApiClient.instance.dio.httpClientAdapter = server;
  });

  /// SQLite dan Dio memakai I/O sungguhan, yang tidak berjalan di fake async.
  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  Future<void> loginWithTemporaryPassword(WidgetTester tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: const LoginPage(),
        routes: {'/main': (_) => const Scaffold(body: Text('BERANDA'))},
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '1001');
    await tester.enterText(fields.at(1), _temporary);
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await waitFor(tester, find.byType(NewPasswordPage));
    expect(find.byType(NewPasswordPage), findsOneWidget);
  }

  Future<void> submit(WidgetTester tester, String password, String confirmation) async {
    final fields = find.descendant(of: find.byType(NewPasswordPage), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), password);
    await tester.enterText(fields.at(1), confirmation);
    await tester.tap(find.text('Simpan dan masuk'));
    await tester.pumpAndSettle();
  }

  testWidgets('Password sementara wajib diganti sebelum masuk', (tester) async {
    await loginWithTemporaryPassword(tester);
    final stored = await tester.runAsync(ApiClient.instance.getAccessToken);
    expect(stored, isNull, reason: 'menutup aplikasi harus kembali ke halaman login');

    await submit(tester, _temporary, _temporary);
    expect(find.text('Jangan memakai password sementara'), findsOneWidget);
    await submit(tester, 'baru-123', 'beda-123');
    expect(find.text('Password tidak sama'), findsOneWidget);
    expect(server.changeToken, isNull);

    await submit(tester, 'baru-123', 'baru-123');
    await waitFor(tester, find.text('BERANDA'));
    expect(find.text('BERANDA'), findsOneWidget);
    expect(server.changeToken, 'Bearer akses-sementara');
    expect(server.password, 'baru-123');
    expect(await tester.runAsync(ApiClient.instance.getAccessToken), 'akses-baru');
  });

  testWidgets('Penolakan server tampil dan bisa dicoba lagi', (tester) async {
    server.rejectedChange = 1;
    await loginWithTemporaryPassword(tester);
    await submit(tester, 'baru-123', 'baru-123');
    await waitFor(tester, find.text('Ditolak server.'));
    expect(find.text('Ditolak server.'), findsOneWidget);
    await submit(tester, 'baru-123', 'baru-123');
    await waitFor(tester, find.text('BERANDA'));
    expect(find.text('BERANDA'), findsOneWidget);
  });

  testWidgets('Lupa Password menjelaskan caranya di layar kecil', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ForgotPasswordPage()));
    expect(find.text('Password direset oleh HR'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
