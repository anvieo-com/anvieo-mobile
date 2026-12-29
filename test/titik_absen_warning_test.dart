import 'package:anvieo_mobile/core/api/api_models.dart';
import 'package:anvieo_mobile/features/absen/pages/titik_absen_page.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _message = 'Sudah ada titik absensi "Lobi" berjarak 5 m dari sini.';

ApiResponse _rejected(int code, Object? body) {
  final request = RequestOptions(path: '/attendance/request-location/check');
  return ApiResponse.fromDioError(DioException(
    requestOptions: request,
    response: Response(requestOptions: request, statusCode: code, data: body),
  ));
}

void main() {
  test('hanya penolakan 409 yang berarti titik sudah ada', () {
    final taken = _rejected(409, {'success': false, 'message': _message});
    expect(isPointTaken(taken), isTrue);
    expect(taken.message, _message);
    // Server lama belum punya pengecekan ini: formulir tetap boleh dibuka.
    expect(isPointTaken(_rejected(404, {'detail': 'Not Found'})), isFalse);
    expect(isPointTaken(ApiResponse(success: true, code: 200, message: '')), isFalse);
  });

  testWidgets('peringatan menampilkan pesan server dan bisa ditutup', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showPointTakenWarning(context, _message),
          child: const Text('ajukan'),
        ),
      ),
    ));
    await tester.tap(find.text('ajukan'));
    await tester.pumpAndSettle();
    expect(find.text('Titik Absensi Sudah Ada'), findsOneWidget);
    expect(find.text(_message), findsOneWidget);

    await tester.tap(find.text('Pilih titik lain'));
    await tester.pumpAndSettle();
    expect(find.text(_message), findsNothing);
  });
}
