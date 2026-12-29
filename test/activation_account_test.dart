import 'dart:convert';
import 'dart:io';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/features/activation/pages/face_capture_page.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

typedef _Reply = (int code, String message);

/// Server tiruan untuk /face/register dan /register.
class _FakeServer implements HttpClientAdapter {
  _Reply face = (200, 'ok');

  /// Balasan /register berurutan; balasan terakhir dipakai berulang.
  List<_Reply> register = [(201, 'ok')];
  int faceCalls = 0;
  int registerCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    _Reply reply = (404, 'tidak dikenal');
    if (options.path.endsWith('/face/register')) {
      faceCalls++;
      reply = face;
    } else if (options.path.endsWith('/auth/register')) {
      reply = register[registerCalls.clamp(0, register.length - 1)];
      registerCalls++;
    }
    final (code, message) = reply;
    return ResponseBody.fromString(
      jsonEncode({'success': code < 300, 'code': code, 'message': message, 'data': null}),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late String photo;
  late _FakeServer server;
  bool? popped;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('anvieo_test_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);
    photo = '${dir.path}/wajah.jpg';
    await File(photo).writeAsBytes([1, 2, 3]);
  });

  tearDownAll(() => dir.delete(recursive: true));

  setUp(() {
    // Plugin deteksi wajah tidak ada di tes; dipanggil saat halaman ditutup.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('google_mlkit_face_detector'),
      (_) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    server = _FakeServer();
    ApiClient.instance.dio.httpClientAdapter = server;
    popped = null;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finishCapture(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            popped = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => const FaceCapturePage(
                  nik: '1001',
                  activationToken: 'token-uji',
                  password: 'rahasia',
                  tenantSchema: 'tenant_a',
                ),
              ),
            );
          },
          child: const Text('buka'),
        ),
      ),
    ));
    await tester.tap(find.text('buka'));
    await settle(tester);
    final dynamic page = tester.state(find.byType(FaceCapturePage));
    await tester.runAsync(() => page.completeCaptureForTest([photo]) as Future<void>);
    await settle(tester);
  }

  testWidgets('Akun berhasil dibuat', (tester) async {
    await finishCapture(tester);
    expect(find.text('Aktivasi Berhasil!'), findsOneWidget);
    await tester.tap(find.text('Login Sekarang'));
    await settle(tester);
    expect(popped, isTrue);
  });

  testWidgets('Akun gagal dibuat tidak dilaporkan berhasil, lalu bisa dicoba lagi', (tester) async {
    server.register = [(500, 'Server sibuk.'), (500, 'Server sibuk.'), (201, 'ok')];
    await finishCapture(tester);
    expect(find.text('Aktivasi Berhasil!'), findsNothing);
    expect(find.text('Akun Belum Dibuat'), findsOneWidget);
    expect(find.textContaining('Server sibuk.'), findsOneWidget);

    await tester.tap(find.text('Coba Lagi'));
    await settle(tester);
    expect(find.text('Akun Belum Dibuat'), findsOneWidget);

    await tester.tap(find.text('Coba Lagi'));
    await settle(tester);
    expect(find.text('Aktivasi Berhasil!'), findsOneWidget);
    expect(server.registerCalls, 3);
    expect(server.faceCalls, 1);
  });

  testWidgets('Kembali setelah akun gagal tidak menandai aktivasi selesai', (tester) async {
    server.register = [(500, 'Server sibuk.')];
    await finishCapture(tester);
    await tester.tap(find.text('Kembali'));
    await settle(tester);
    expect(popped, isFalse);
  });

  testWidgets('Akun ternyata sudah terbuat saat dicoba lagi', (tester) async {
    server.register = [(500, 'Timeout.'), (409, 'Account is already registered. Please login.')];
    await finishCapture(tester);
    await tester.tap(find.text('Coba Lagi'));
    await settle(tester);
    expect(find.text('Aktivasi Berhasil!'), findsOneWidget);
  });

  testWidgets('Username bentrok tetap dianggap gagal', (tester) async {
    server.register = [(409, 'Username is already taken.')];
    await finishCapture(tester);
    expect(find.text('Akun Belum Dibuat'), findsOneWidget);
  });

  testWidgets('Foto wajah ditolak: alasan server tampil, akun tidak dibuat', (tester) async {
    server.face = (403, 'Wajah tidak cocok dengan foto Anda di data HR.');
    await finishCapture(tester);
    expect(find.text('Aktivasi Gagal'), findsOneWidget);
    expect(find.textContaining('Wajah tidak cocok dengan foto Anda di data HR.'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsNothing);
    expect(server.registerCalls, 0);
  });
}
