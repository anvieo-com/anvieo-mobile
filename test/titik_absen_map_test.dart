import 'dart:convert';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/features/absen/pages/checkin_map_page.dart';
import 'package:anvieo_mobile/features/absen/pages/titik_absen_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Api implements HttpClientAdapter {
  Map<String, Object?> answer = {};
  var calls = 0;
  Object? scope;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async {
    if (options.path.endsWith('/attendance/locations')) {
      calls++;
      scope = options.queryParameters['scope'];
    }
    return ResponseBody.fromString(jsonEncode(answer), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _points(List<Object> items) => {
      'success': true,
      'code': 200,
      'message': 'ok',
      'data': {'items': items, 'total': items.length},
    };

// Sekitar 1,1 km di utara titik tengah bawaan peta (GPS tidak ada di tes).
const _branch = {'id': 'a', 'name': 'Agnia Guesthouse', 'type': 'cabang', 'lat': -6.9075, 'lng': 107.6191, 'radius': 20};
const _approved = {'id': '7', 'name': 'Lobi', 'type': 'workshop', 'lat': -6.9180, 'lng': 107.6195, 'radius': 20};

void main() {
  late _Api api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    ApiClient.instance.dio.httpClientAdapter = api = _Api();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => '.dart_tool/test_tiles',
    );
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: TitikAbsenPage()));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('titik cabang dan titik yang disetujui tampil sebagai marker', (tester) async {
    api.answer = _points([_branch, _approved]);
    await open(tester);

    final markers = tester.widgetList<MarkerLayer>(find.byType(MarkerLayer)).expand((layer) => layer.markers);
    final names = [for (final marker in markers) if (marker.child case final AttendancePointMarker point) point.name];
    expect(names, ['Agnia Guesthouse', 'Lobi']);
    expect(find.textContaining('Lobi • '), findsOneWidget);
    expect(api.scope, 'wilayah');
  });

  testWidgets('titik yang jauh dibuka lewat kartu titik terdekat', (tester) async {
    api.answer = _points([_branch]);
    await open(tester);
    expect(find.byType(AttendancePointMarker), findsNothing);

    await tester.tap(find.text('Agnia Guesthouse • 1,1 km'));
    await tester.pump();
    expect(find.byType(AttendancePointMarker), findsOneWidget);
  });

  testWidgets('titik di wilayah dibuka satu per satu dari dekat', (tester) async {
    const far = {'id': 'b', 'name': 'Agnia Bistro', 'type': 'cabang', 'lat': -6.9500, 'lng': 107.6600, 'radius': 20};
    api.answer = _points([_branch, far]);
    await open(tester);
    expect(find.byType(AttendancePointMarker), findsNothing);

    String shown() => tester.widget<AttendancePointMarker>(find.byType(AttendancePointMarker)).name;
    await tester.tap(find.text('Lihat 2 titik'));
    await tester.pump();
    expect(shown(), 'Agnia Guesthouse');

    await tester.tap(find.text('1/2 Berikutnya'));
    await tester.pump();
    expect(shown(), 'Agnia Bistro');

    await tester.tap(find.text('2/2 Berikutnya'));
    await tester.pump();
    expect(shown(), 'Agnia Guesthouse');
  });

  testWidgets('peta bawaan satelit dan bisa diganti ke normal', (tester) async {
    api.answer = _points([_approved]);
    await open(tester);
    String url() => tester.widget<TileLayer>(find.byType(TileLayer)).urlTemplate!;
    expect(url(), contains('World_Imagery'));

    await tester.tap(find.byTooltip('Peta normal'));
    await tester.pump();
    expect(url(), contains('openstreetmap'));
    expect(find.byType(AttendancePointMarker), findsOneWidget);

    await tester.tap(find.byTooltip('Peta satelit'));
    await tester.pump();
    expect(url(), contains('World_Imagery'));
  });

  testWidgets('cabang tanpa titik dan kegagalan memuat dibedakan', (tester) async {
    api.answer = {'success': false, 'code': 500, 'message': 'Titik absen cabang gagal dimuat.', 'data': null};
    await open(tester);
    expect(find.textContaining('gagal dimuat'), findsOneWidget);

    api.answer = _points([]);
    await tester.tap(find.textContaining('gagal dimuat'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('Belum ada titik absen di wilayah Anda.'), findsOneWidget);
    expect(api.calls, 2);
  });
}
