import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:anvieo_mobile/core/routes/app_routes.dart';
import 'package:anvieo_mobile/features/auth/login_page.dart';
import 'package:anvieo_mobile/features/splash/splash_page.dart';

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
}
