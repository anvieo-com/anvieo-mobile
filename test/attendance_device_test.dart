import 'dart:convert';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/services/attendance_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _AttendanceApi implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool reject = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = reject
        ? {
            'success': false,
            'code': 400,
            'message': 'Di luar jendela jam check-out.',
            'errors': {'attempt_id': 'referensi-uji'},
          }
        : {'success': true, 'code': 200, 'message': 'Tercatat'};
    return ResponseBody.fromString(
      jsonEncode(body),
      reject ? 400 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.anvieo/device_info');
  late _AttendanceApi api;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    api = _AttendanceApi();
    ApiClient.instance.dio.httpClientAdapter = api;
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('check-in dan check-out mengirim pembacaan perangkat terbaru', () async {
    var battery = 21;
    var network = 'WiFi';
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'getPowerInfo') {
        return {'battery_level': battery, 'power_save_mode': battery < 25};
      }
      return {
        'connection_type': network,
        if (network == 'WiFi') ...{'wifi_rssi': -64, 'wifi_signal_level': 3},
        if (network == 'Mobile Data') ...{
          'cellular_dbm': -105,
          'cellular_signal_level': 2,
          'cellular_signal_metric': 'lte_rsrp',
        },
      };
    });
    final service = AttendanceService();
    expect(
      (await service.clockIn(
        lat: 1,
        lng: 2,
        address: 'Lobi',
        gpsAccuracy: 5,
      )).success,
      isTrue,
    );
    battery = 62;
    network = 'Mobile Data';
    expect(
      (await service.clockOut(
        lat: 1,
        lng: 2,
        address: 'Lobi',
        gpsAccuracy: 7,
      )).success,
      isTrue,
    );

    final checkIn = api.requests.first.data as Map;
    final checkOut = api.requests.last.data as Map;
    expect(checkIn['battery'], 21);
    expect(checkIn['signal_strength'], -64);
    expect(checkIn['device_diagnostics']['signal_source'], 'wifi_rssi');
    expect(checkIn['device_diagnostics']['power_save_mode'], isTrue);
    expect(checkOut['battery'], 62);
    expect(checkOut['network_type'], 'Mobile Data');
    expect(checkOut['signal_strength'], -105);
    expect(checkOut['gps_accuracy'], 7);
    expect(checkOut['device_diagnostics']['signal_source'], 'lte_rsrp');
    expect(checkOut.containsKey('signal_rssi'), isFalse);
  });

  test(
    'pengiriman tetap berjalan tanpa pembacaan native dan menampilkan alasan API',
    () async {
      api.reject = true;
      final response = await AttendanceService().clockOut(
        lat: 1,
        lng: 2,
        address: 'Lobi',
        gpsAccuracy: 8,
      );
      final request = api.requests.single.data as Map;
      expect(request.containsKey('battery'), isFalse);
      expect(request.containsKey('signal_strength'), isFalse);
      expect(
        response.message,
        'Di luar jendela jam check-out.\nReferensi: referensi-uji',
      );
    },
  );
}
