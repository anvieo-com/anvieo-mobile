import 'dart:convert';

import 'package:anvieo_mobile/core/api/api_client.dart';
import 'package:anvieo_mobile/core/api/api_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api implements HttpClientAdapter {
  _Api({required this.resetHeader});
  final bool resetHeader;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? _, Future<void>? _) async =>
      ResponseBody.fromString(jsonEncode({'detail': 'Password Anda baru direset.'}), 403, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (resetHeader) 'x-password-change-required': ['true'],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => ApiClient.instance.onPasswordReset = null);

  for (final reset in [true, false]) {
    testWidgets('403 ${reset ? 'karena reset password memanggil' : 'lain tidak memanggil'} jalan ke login', (tester) async {
      var calls = 0;
      ApiClient.instance.onPasswordReset = () => calls++;
      ApiClient.instance.dio.httpClientAdapter = _Api(resetHeader: reset);

      final error = await tester.runAsync(() async {
        try {
          await ApiClient.instance.dio.get<Object?>('/attendance/locations');
        } on DioException catch (e) {
          return e;
        }
        return null;
      });

      expect(calls, reset ? 1 : 0);
      expect(ApiResponse.fromDioError(error!).message, 'Password Anda baru direset.');
    });
  }
}
