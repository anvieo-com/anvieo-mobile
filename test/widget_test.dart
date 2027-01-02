import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:anvieo_mobile/core/routes/app_routes.dart';
import 'package:anvieo_mobile/features/auth/legal_document_sheet.dart';
import 'package:anvieo_mobile/features/auth/login_grid_background.dart';
import 'package:anvieo_mobile/features/auth/login_page.dart';
import 'package:anvieo_mobile/features/splash/splash_page.dart';

/// Latar halaman login beranimasi terus, sehingga `pumpAndSettle` tidak pernah
/// selesai kecuali animasi dimatikan seperti lewat pengaturan perangkat.
void _disableAnimations(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// Preloader splash memeriksa internet, GPS, dan izin (lokasi/kamera/notifikasi)
/// via plugin. Di lingkungan tes plugin itu tidak ada, jadi palsukan semuanya
/// "terpenuhi" agar splash melanjutkan ke halaman login seperti di perangkat.
void _mockPrerequisitesSatisfied(WidgetTester tester) {
  final messenger = tester.binding.defaultBinaryMessenger;
  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
  const geolocator = MethodChannel('flutter.baseflow.com/geolocator');
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

  messenger.setMockMethodCallHandler(
    connectivity,
    (call) async => call.method == 'check' ? <String>['wifi'] : null,
  );
  messenger.setMockMethodCallHandler(geolocator, (call) async {
    switch (call.method) {
      case 'isLocationServiceEnabled':
        return true;
      case 'checkPermission':
      case 'requestPermission':
        return 3; // LocationPermission.always
    }
    return null;
  });
  messenger.setMockMethodCallHandler(permissions, (call) async {
    switch (call.method) {
      case 'checkPermissionStatus':
        return 1; // PermissionStatus.granted
      case 'requestPermissions':
        return <int, int>{};
    }
    return null;
  });

  addTearDown(() {
    messenger.setMockMethodCallHandler(connectivity, null);
    messenger.setMockMethodCallHandler(geolocator, null);
    messenger.setMockMethodCallHandler(permissions, null);
  });
}

void main() {
  late Directory databaseDir;

  setUpAll(() async {
    // SQLite asli di folder sementara, bukan plugin perangkat.
    databaseDir = await Directory.systemTemp.createTemp('anvieo_test_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(databaseDir.path);
  });

  tearDownAll(() => databaseDir.delete(recursive: true));

  setUp(() {
    // Penyimpanan kosong: tidak ada tenant maupun token tersimpan.
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Tanpa sesi login, splash berpindah ke halaman login', (tester) async {
    _disableAnimations(tester);
    _mockPrerequisitesSatisfied(tester);
    // Rute asli tanpa AppTheme: tema memuat font Inter lewat google_fonts,
    // yang mengunduh dari internet dan selalu gagal di lingkungan tes.
    await tester.pumpWidget(
      MaterialApp(initialRoute: AppRoutes.splash, routes: AppRoutes.routes),
    );
    expect(find.byType(SplashPage), findsOneWidget);

    // Membuka SQLite memakai I/O sungguhan yang tidak berjalan di fake async,
    // jadi beri waktu nyata sambil memajukan jeda splash. Maksimal 5 detik.
    for (var i = 0; i < 100 && find.byType(LoginPage).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byType(SplashPage), findsNothing);
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Lupa Password?'), findsOneWidget);
  });

  testWidgets('Prasyarat belum lengkap: splash menampilkan daftar persiapan',
      (tester) async {
    _disableAnimations(tester);
    _mockPrerequisitesSatisfied(tester);
    // Layar HP portrait: preloader dirancang satu halaman tanpa scroll.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    // Matikan koneksi internet (item wajib) → seharusnya tertahan di preloader.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async => call.method == 'check' ? <String>['none'] : null,
    );
    await tester.pumpWidget(
      MaterialApp(initialRoute: AppRoutes.splash, routes: AppRoutes.routes),
    );
    for (var i = 0;
        i < 100 && find.text('Persiapan Aplikasi').evaluate().isEmpty;
        i++) {
      await tester
          .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump();

    expect(find.text('Persiapan Aplikasi'), findsOneWidget);
    expect(find.text('Koneksi Internet'), findsOneWidget);
    expect(find.byType(LoginPage), findsNothing);
  });

  testWidgets('Dokumen login bisa dibaca sebelum masuk', (tester) async {
    _disableAnimations(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pumpAndSettle();

    for (final (title, firstSection, lastSection) in [
      ('Ketentuan Layanan', 'Akun dan akses', 'Bantuan dan akses akun'),
      (
        'Kebijakan Privasi',
        'Akun dan administrasi karyawan',
        'Izin dan permintaan terkait data',
      ),
    ]) {
      final link = find.widgetWithText(TextButton, title);
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();

      final sheet = find.byType(LegalDocumentSheet);
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text(title)), findsOneWidget);
      expect(find.text(firstSection).hitTestable(), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text(lastSection),
        150,
        scrollable: find.descendant(
          of: sheet,
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text(lastSection).hitTestable(), findsOneWidget);

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    }

    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('Latar login beranimasi tanpa menghalangi isian', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(LoginGridBackground), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.enterText(find.byType(TextFormField).first, 'HK-001');
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('HK-001'), findsOneWidget);

    // Animasi dimatikan pengguna: latar berhenti meminta frame baru.
    _disableAnimations(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
