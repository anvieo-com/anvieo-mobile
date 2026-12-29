import 'dart:convert';
import 'dart:typed_data';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/features/activation/activation_page.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server tiruan: mencatat request dan membalas seperti API aktivasi.
class _FakeServer implements HttpClientAdapter {
  final calls = <(String, Map<String, dynamic>)>[];
  int activateStatus = 200;

  int count(String path) => calls.where((c) => c.$1.endsWith(path)).length;
  Map<String, dynamic> last(String path) =>
      calls.lastWhere((c) => c.$1.endsWith(path)).$2;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = Map<String, dynamic>.from(options.data as Map);
    calls.add((options.path, body));
    if (options.path.endsWith('/check-employee')) {
      return _json(200, 'ok', {'tenant_schema': 'tenant_a'});
    }
    if (options.path.endsWith('/activate')) {
      return activateStatus == 200
          ? _json(200, 'ok', {'activation_token': 'token-uji'})
          : _json(activateStatus, 'Account is already registered.', null);
    }
    return _json(404, 'tidak dikenal', null);
  }

  ResponseBody _json(int code, String message, Object? data) =>
      ResponseBody.fromString(
        jsonEncode({'success': code == 200, 'code': code, 'message': message, 'data': data}),
        code,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

void main() {
  late _FakeServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    server = _FakeServer();
    ApiClient.instance.dio.httpClientAdapter = server;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> submitForm(WidgetTester tester, {String nik = '1001'}) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), nik);
    await tester.enterText(fields.at(1), '081111111111');
    await tester.enterText(fields.at(2), 'rahasia');
    await tester.enterText(fields.at(3), 'rahasia');
    await tester.tap(find.text('Selanjutnya'));
    await settle(tester);
  }

  testWidgets('Data diri valid langsung ke langkah wajah', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ActivationPage()));
    await submitForm(tester);
    expect(find.text('Verifikasi Wajah'), findsOneWidget);
    expect(server.count('/activate'), 1);
    expect(server.last('/activate')['nik'], '1001');
  });

  testWidgets('NIK hotel berhuruf diterima', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ActivationPage()));
    await submitForm(tester, nik: 'HTL-001');
    expect(find.text('Verifikasi Wajah'), findsOneWidget);
    expect(server.last('/activate')['nik'], 'HTL-001');
  });

  testWidgets('Aktivasi ditolak: tetap di langkah data diri', (tester) async {
    server.activateStatus = 409;
    await tester.pumpWidget(const MaterialApp(home: ActivationPage()));
    await submitForm(tester);
    expect(find.text('Sudah Terdaftar'), findsOneWidget);
    expect(find.text('Verifikasi Wajah'), findsNothing);
  });
}
