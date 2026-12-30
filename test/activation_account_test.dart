import 'dart:convert';
import 'dart:io';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/database/user_database.dart';
import 'package:anvieo_mobile/features/activation/activation_page.dart';
import 'package:anvieo_mobile/features/activation/pages/face_capture_page.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

typedef _Reply = (int code, String message);

/// Server tiruan untuk seluruh alur aktivasi sampai login.
class _FakeServer implements HttpClientAdapter {
  _Reply face = (200, 'ok');
  bool offlineForFace = false;

  /// Balasan /register berurutan; balasan terakhir dipakai berulang.
  List<_Reply> register = [(201, 'ok')];
  int faceCalls = 0;
  int registerCalls = 0;
  int activateCalls = 0;
  int loginCalls = 0;
  int loginStatus = 200;

  /// Foto profil yang tersimpan di akun login.
  String? avatar;
  final registrationBodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    _Reply reply = (404, 'tidak dikenal');
    Object? data;
    if (options.path.endsWith('/check-employee')) {
      reply = (200, 'ok');
      data = {'tenant_schema': 'tenant_a'};
    } else if (options.path.endsWith('/activate')) {
      activateCalls++;
      reply = (200, 'ok');
      data = {'activation_token': 'token-uji', 'name': 'Siti Rahma'};
    } else if (options.path.endsWith('/auth/login')) {
      loginCalls++;
      reply = (loginStatus, 'login');
      if (loginStatus == 200) data = _session;
    } else if (options.path.endsWith('/auth/avatar')) {
      if (options.method == 'PUT') avatar = (options.data as Map)['avatar'] as String?;
      reply = (200, 'ok');
      data = {'avatar': avatar};
    } else if (options.path.endsWith('/face/register')) {
      faceCalls++;
      if (offlineForFace) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
      }
      reply = face;
    } else if (options.path.endsWith('/auth/register')) {
      registrationBodies.add(Map<String, dynamic>.from(options.data as Map));
      reply = register[registerCalls.clamp(0, register.length - 1)];
      registerCalls++;
      if (reply.$1 == 201) data = _session;
    }
    final (code, message) = reply;
    return ResponseBody.fromString(
      jsonEncode({'success': code < 300, 'code': code, 'message': message, 'data': data}),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  static const _session = {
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
    'token': {'access_token': 'akses-uji', 'refresh_token': 'refresh-uji'},
  };

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory dir;
  late String photo;
  late _FakeServer server;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('anvieo_test_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(dir.path);
    photo = '${dir.path}/wajah.jpg';
    await File(photo).writeAsBytes([1, 2, 3]);
  });

  tearDownAll(() => dir.delete(recursive: true));

  setUp(() async {
    // Plugin deteksi wajah tidak ada di tes; dipanggil saat halaman ditutup.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('google_mlkit_face_detector'),
      (_) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    server = _FakeServer();
    await UserDatabase.clearAll();
    ApiClient.instance.dio.httpClientAdapter = server;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder field(int index) => find.byType(TextFormField).at(index);

  Future<void> enter(WidgetTester tester, int index, String value) async {
    await tester.ensureVisible(field(index));
    await tester.enterText(field(index), value);
  }

  Future<void> capture(WidgetTester tester) async {
    final dynamic page = tester.state(find.byType(FaceCapturePage));
    await tester.runAsync(() => page.completeCaptureForTest([photo]) as Future<void>);
    await settle(tester);
  }

  /// Isi data diri, lalu selesaikan foto wajah.
  Future<void> finishCapture(WidgetTester tester, {String email = ''}) async {
    await tester.pumpWidget(MaterialApp(
      home: const ActivationPage(),
      routes: {
        '/main': (_) => const Scaffold(body: Text('Beranda')),
        '/login': (_) => const Scaffold(body: Text('Halaman login')),
      },
    ));
    final values = ['1001', '081111111111', email, 'rahasia', 'rahasia'];
    for (var i = 0; i < values.length; i++) {
      await enter(tester, i, values[i]);
    }
    await tester.tap(find.text('Selanjutnya'));
    await settle(tester);
    await capture(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.tap(find.text('Selesai & Login'));
    await settle(tester);
  }

  testWidgets('Wajah tersimpan: konfirmasi tampil, akun belum dibuat', (tester) async {
    await finishCapture(tester, email: 'kontak@example.com');
    for (final text in ['Siti Rahma', '1001', '081111111111', 'kontak@example.com']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('rahasia'), findsNothing);
    expect(server.faceCalls, 1);
    expect(server.registerCalls, 0);
  });

  testWidgets('Selesai & Login membuat akun lalu langsung masuk', (tester) async {
    await finishCapture(tester);
    await finish(tester);
    expect(server.registrationBodies.single, isNot(contains('email')));
    expect(server.registrationBodies.single['username'], '1001');
    expect(find.text('Beranda'), findsOneWidget);
    expect(server.loginCalls, 0);
    expect(await ApiClient.instance.getAccessToken(), 'akses-uji');
    // Foto wajah depan menjadi foto profil, di server maupun di HP.
    expect(server.avatar, base64Encode([1, 2, 3]));
    expect((await UserDatabase.getUser())?['avatar'], server.avatar);
  });

  testWidgets('Akun gagal dibuat: tetap di konfirmasi dan bisa dicoba lagi', (tester) async {
    server.register = [(500, 'Server sibuk.'), (201, 'ok')];
    await finishCapture(tester, email: 'kontak@example.com');
    await finish(tester);
    expect(find.text('Server sibuk.'), findsOneWidget);
    expect(find.text('Beranda'), findsNothing);

    await tester.tap(find.text('Mengerti'));
    await settle(tester);
    await finish(tester);
    expect(find.text('Beranda'), findsOneWidget);
    expect(server.registerCalls, 2);
    expect(server.faceCalls, 1);
    expect(
      server.registrationBodies.map((body) => body['email']),
      everyElement('kontak@example.com'),
    );
  });

  testWidgets('Akun ternyata sudah terbuat: masuk lewat login', (tester) async {
    server.register = [(409, 'Account is already registered. Please login.')];
    await finishCapture(tester);
    await finish(tester);
    expect(server.loginCalls, 1);
    expect(find.text('Beranda'), findsOneWidget);
    expect(server.avatar, base64Encode([1, 2, 3]));
  });

  testWidgets('Foto profil yang sudah ada tidak ditimpa foto aktivasi', (tester) async {
    server.avatar = 'Zm90byBsYW1h';
    await finishCapture(tester);
    await finish(tester);
    expect(find.text('Beranda'), findsOneWidget);
    expect(server.avatar, 'Zm90byBsYW1h');
    expect((await UserDatabase.getUser())?['avatar'], 'Zm90byBsYW1h');
  });

  testWidgets('Login otomatis gagal: diarahkan ke halaman login', (tester) async {
    server.register = [(409, 'Account is already registered. Please login.')];
    server.loginStatus = 401;
    await finishCapture(tester);
    await finish(tester);
    expect(find.text('Halaman login'), findsOneWidget);
    expect(find.text('Akun Anda sudah aktif. Silakan login.'), findsOneWidget);
  });

  testWidgets('Username bentrok tetap dianggap gagal', (tester) async {
    server.register = [(409, 'Username is already taken.')];
    await finishCapture(tester);
    await finish(tester);
    expect(find.text('Username is already taken.'), findsOneWidget);
    expect(server.loginCalls, 0);
  });

  testWidgets('Token aktivasi kedaluwarsa: ulangi dari data diri', (tester) async {
    server.register = [(401, 'Invalid or expired activation token.')];
    await finishCapture(tester);
    await finish(tester);
    expect(find.textContaining('Sesi aktivasi sudah berakhir'), findsOneWidget);
    await tester.tap(find.text('Mengerti'));
    await settle(tester);
    await tester.tap(find.text('Selanjutnya'));
    await settle(tester);
    expect(server.activateCalls, 2);
    expect(find.byType(FaceCapturePage), findsOneWidget);
  });

  testWidgets('Mengubah email tidak mengulang foto, mengubah NIK mengulang', (tester) async {
    await finishCapture(tester);
    await tester.tap(find.text('Ubah'));
    await settle(tester);
    await enter(tester, 2, 'baru@example.com');
    await tester.tap(find.text('Selanjutnya'));
    await settle(tester);
    expect(find.text('baru@example.com'), findsOneWidget);
    expect(server.activateCalls, 1);

    await tester.tap(find.text('Ubah'));
    await settle(tester);
    await enter(tester, 0, '1002');
    await tester.tap(find.text('Selanjutnya'));
    await settle(tester);
    expect(server.activateCalls, 2);
    expect(find.byType(FaceCapturePage), findsOneWidget);
  });

  testWidgets('Foto wajah ditolak: alasan server tampil, bisa ulangi foto', (tester) async {
    server.face = (403, 'Wajah tidak cocok dengan foto Anda di data HR.');
    await finishCapture(tester);
    expect(find.text('Wajah tidak cocok dengan foto Anda di data HR.'), findsOneWidget);
    expect(find.text('Selesai & Login'), findsNothing);

    await tester.tap(find.text('Ulangi Foto'));
    await settle(tester);
    server.face = (200, 'ok');
    await capture(tester);
    expect(find.text('Selesai & Login'), findsOneWidget);
    expect(server.registerCalls, 0);
  });

  testWidgets('Koneksi putus: foto yang sama dikirim ulang', (tester) async {
    server.offlineForFace = true;
    await finishCapture(tester);
    server.offlineForFace = false;
    await tester.tap(find.text('Kirim Ulang'));
    await settle(tester);
    expect(find.text('Selesai & Login'), findsOneWidget);
    expect(server.faceCalls, 2);
  });
}
