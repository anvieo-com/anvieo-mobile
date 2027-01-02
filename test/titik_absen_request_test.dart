import 'dart:convert';
import 'dart:io';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/services/address_service.dart';
import 'package:anvieo_mobile/features/absen/pages/titik_absen_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Fake implements HttpClientAdapter {
  _Fake(this.answer);

  Object Function() answer;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(answer()), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _address = 'Telaga Sari, Balikpapan Kota, Balikpapan, Kalimantan Timur, 76121, Indonesia';

void main() {
  late Directory databaseDir;
  late _Fake hotel;
  late _Fake nominatim;

  setUp(() async {
    databaseDir = await Directory.systemTemp.createTemp('anvieo_test_');
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(databaseDir.path);
    FlutterSecureStorage.setMockInitialValues({});
    hotel = _Fake(() => {'success': true, 'code': 200, 'message': 'Menunggu persetujuan admin.', 'data': {}});
    ApiClient.instance.dio.httpClientAdapter = hotel;
    nominatim = _Fake(() => {'display_name': _address});
    addressService = AddressService(dio: Dio()..httpClientAdapter = nominatim);
  });

  tearDown(() => databaseDir.delete(recursive: true));

  Future<void> settle(WidgetTester tester, Finder target) async {
    for (var i = 0; i < 100 && target.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(target, findsOneWidget);
  }

  /// Beranda → peta → formulir, seperti urutan halaman di aplikasi.
  Future<void> openForm(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('beranda'))));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('peta'))));
    await tester.pumpAndSettle();
    navigator.push(MaterialPageRoute<void>(
      builder: (_) => const TitikAbsenRequestFormPage(lat: -1.2654, lng: 116.8312, gpsAccuracy: 5),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Finder field(String label) => find.widgetWithText(TextFormField, '$label *');

  Future<void> fillAndSend(WidgetTester tester) async {
    await tester.enterText(field('Nama Lokasi'), 'Lobi');
    await tester.enterText(field('Nama Kontak'), 'Budi');
    await tester.enterText(field('No. Telp / WA'), '08000000');
    await tester.tap(find.text('Kirim Pengajuan'));
    await tester.pump();
  }

  testWidgets('alamat dan radius 20 m ikut terkirim, lalu kembali ke beranda', (tester) async {
    await openForm(tester);
    await settle(tester, find.text(_address));
    expect(find.text('20 m'), findsOneWidget);
    expect(nominatim.requests, hasLength(1));
    expect(nominatim.requests.single.queryParameters, containsPair('lat', -1.2654));

    await fillAndSend(tester);
    await settle(tester, find.text('Pengajuan Terkirim'));
    final sent = hotel.requests.singleWhere((r) => r.path.endsWith('/request-location')).data as Map;
    expect(sent['address'], _address);
    expect(sent['radius'], 20);
    expect(sent['lat'], -1.2654);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('beranda'), findsOneWidget);
    expect(find.text('peta'), findsNothing);
    expect(find.byType(TitikAbsenRequestFormPage), findsNothing);
  });

  testWidgets('alamat bisa diisi sendiri bila tidak ditemukan', (tester) async {
    nominatim.answer = () => {'error': 'Unable to geocode'};
    await openForm(tester);
    await settle(tester, find.textContaining('Alamat tidak ditemukan'));

    await fillAndSend(tester);
    expect(find.text('Alamat wajib diisi'), findsOneWidget);
    expect(hotel.requests, isEmpty);

    await tester.enterText(field('Alamat'), 'Jl. Contoh 1');
    await tester.tap(find.text('Kirim Pengajuan'));
    await tester.pump();
    await settle(tester, find.text('Pengajuan Terkirim'));
    expect((hotel.requests.last.data as Map)['address'], 'Jl. Contoh 1');
  });
}
