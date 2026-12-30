import 'dart:convert';
import 'dart:typed_data';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/features/home/widgets/menu_grid.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

class _Location extends GeolocatorPlatform {
  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    return Position(
      latitude: -6.9,
      longitude: 107.6,
      timestamp: DateTime.utc(2026, 2, 10, 3),
      accuracy: 12,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

class _Api implements HttpClientAdapter {
  Map<String, dynamic>? sent;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'POST') sent = options.data as Map<String, dynamic>;
    final data = options.path.endsWith('/correction-options')
        ? {
            'today': '2026-02-10',
            'attendance_date': '2026-02-10',
            'timezone': 'Asia/Jakarta',
            'options': [
              if (sent == null)
                {
                  'shift_id': 10,
                  'shift_name': 'Pagi',
                  'shift_start': '2026-02-10T08:00:00+07:00',
                  'shift_end': '2026-02-10T17:00:00+07:00',
                  'kinds': ['late_in', 'missed_in'],
                },
            ],
          }
        : [
            if (sent != null)
              {
                'kind': 'late_in',
                'attendance_date': '2026-02-10',
                'shift_name': 'Pagi',
                'reason': sent!['reason'],
                'status': 'pending',
              },
          ];
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'code': 200,
        'message': 'Pengajuan dikirim ke HR.',
        'data': data,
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

void main() {
  testWidgets('menu dan formulir mengirim bukti GPS tanpa input koordinat', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final originalLocation = GeolocatorPlatform.instance;
    GeolocatorPlatform.instance = _Location();
    addTearDown(() => GeolocatorPlatform.instance = originalLocation);

    final api = _Api();
    final dio = ApiClient.instance.dio;
    final originalAdapter = dio.httpClientAdapter;
    dio.httpClientAdapter = api;
    addTearDown(() => dio.httpClientAdapter = originalAdapter);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MenuGrid(
            menus: [HomeMenu.attendanceCorrection, HomeMenu.permission],
          ),
        ),
      ),
    );
    expect(
      tester.getCenter(find.text('Keterlambatan')).dx,
      lessThan(tester.getCenter(find.text('Ijin')).dx),
    );
    await tester.tap(find.text('Keterlambatan'));
    await tester.pumpAndSettle();
    expect(find.text('Terlambat check-in'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    await tester.tap(find.text('Kirim ke HR'));
    await tester.pumpAndSettle();
    expect(find.text('Isi alasan pengajuan.'), findsOneWidget);
    expect(api.sent, isNull);
    await tester.enterText(find.byType(TextFormField), '  Jalan terputus  ');
    await tester.tap(find.text('Kirim ke HR'));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(api.sent, isNotNull);
    expect(api.sent, containsPair('kind', 'late_in'));
    expect(api.sent, containsPair('shift_id', 10));
    expect(api.sent, containsPair('attendance_date', '2026-02-10'));
    expect(api.sent, containsPair('reason', 'Jalan terputus'));
    expect(api.sent, containsPair('lat', -6.9));
    expect(api.sent, containsPair('lng', 107.6));
    expect(api.sent, containsPair('gps_accuracy', 12));
    expect(
      api.sent,
      containsPair('gps_captured_at', '2026-02-10T03:00:00.000Z'),
    );
    expect(api.sent!.containsKey('proposed_local_time'), isFalse);
    expect(find.text('Menunggu HR'), findsOneWidget);
  });
}
