import 'package:anvieo_mobile/features/absen/pages/checkin_map_page.dart';
import 'package:anvieo_mobile/features/absen/utils/attendance_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('radius titik absen mengikuti server, bawaan 30 m', () {
    final json = {'id': '1', 'name': 'Hotel', 'lat': -1.25, 'lng': 116.9};
    expect(AbsenLocation.fromJson({...json, 'radius': 150}).radius, 150);
    expect(AbsenLocation.fromJson(json).radius, 30);
  });

  test('zona waktu cabang WITA satu jam di depan WIB', () {
    final wib = AttendanceValidator.getNowInEmployeeTimezone('Asia/Jakarta');
    final wita = AttendanceValidator.getNowInEmployeeTimezone('Asia/Makassar');
    expect(wita.hour, (wib.hour + 1) % 24);
  });
}
