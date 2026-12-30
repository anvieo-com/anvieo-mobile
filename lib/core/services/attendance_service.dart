import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_models.dart';
import '../database/attendance_database.dart';
import 'device_info_service.dart';

class AttendanceService {
  final _client = ApiClient.instance;

  Future<ApiResponse> getCorrectionOptions(String? day) =>
      _correctionGet(AppConfig.attendanceCorrectionOptions, day == null ? null : {'attendance_date': day});

  Future<ApiResponse> getCorrectionRequests() =>
      _correctionGet(AppConfig.attendanceCorrectionRequests, null);

  Future<ApiResponse> _correctionGet(String path, Map<String, dynamic>? query) async {
    try {
      final response = await _client.dio.get(path, queryParameters: query);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (error) {
      return _clockError(error);
    }
  }

  Future<ApiResponse> submitCorrection({
    required String kind,
    required String date,
    required int shiftId,
    required String reason,
    String? proposedTime,
  }) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return ApiResponse(success: false, code: 400, message: 'Aktifkan GPS untuk mengirim pengajuan.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) {
        return ApiResponse(success: false, code: 403, message: 'Izinkan akses lokasi untuk mengirim pengajuan.');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final device = await DeviceInfoService.forAttendance();
      final response = await _client.dio.post(AppConfig.attendanceCorrectionRequests, data: {
        ...device,
        'kind': kind,
        'attendance_date': date,
        'shift_id': shiftId,
        'reason': reason,
        'proposed_local_time': ?proposedTime,
        'lat': position.latitude,
        'lng': position.longitude,
        'gps_accuracy': position.accuracy,
        'gps_captured_at': position.timestamp.toUtc().toIso8601String(),
        'is_fake_gps': position.isMocked,
      });
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (error) {
      return _clockError(error);
    } catch (_) {
      return ApiResponse(success: false, code: 400, message: 'GPS belum tersedia. Periksa layanan lokasi, lalu coba lagi.');
    }
  }

  Future<ApiResponse> getTodayAttendance() async {
    try {
      final response = await _client.dio.get(AppConfig.attendanceToday);
      final apiResponse = ApiResponse.fromJson(response.data, null);

      // Simpan snapshot hari ini ke SQLite untuk halaman Riwayat & fallback
      // offline saat API tidak bisa dijangkau. Item shift disimpan lengkap
      // (termasuk objek shift bersarang) di kolom `payload`, ditambah kolom
      // flat untuk query kalender.
      if (apiResponse.success && apiResponse.data is Map<String, dynamic>) {
        final data = apiResponse.data as Map<String, dynamic>;
        final rawShifts = data['shifts_today'];
        final records = rawShifts is List
            ? rawShifts
                .whereType<Map>()
                .map((s) => _apiItemToDbRow(Map<String, dynamic>.from(s), data))
                .toList()
            : <Map<String, dynamic>>[];
        try {
          await AttendanceDatabase.saveTodayAttendance(
            records,
            data['is_day_off'] == true,
            message: apiResponse.message,
          );
        } catch (e) {
          _logCacheError('hari ini', e);
        }
      }
      return apiResponse;
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> getAttendanceHistory(
    String startDate,
    String endDate, {
    bool includeFaceAnomalies = false,
  }) async {
    try {
      final response = await _client.dio.get(
        AppConfig.attendanceHistory,
        queryParameters: {
          'start_date': startDate,
          'end_date': endDate,
          if (includeFaceAnomalies) 'include_face_anomalies': true,
        },
      );
      final apiResponse = ApiResponse.fromJson(response.data, null);
      if (apiResponse.success && apiResponse.data != null) {
        List<dynamic>? rawList;
        if (apiResponse.data is List) {
          rawList = apiResponse.data as List;
        } else if (apiResponse.data is Map<String, dynamic>) {
          final map = apiResponse.data as Map<String, dynamic>;
          rawList = (map['items'] ?? map['records'] ?? map['data'] ?? map['attendance']) as List?;
        }

        // Daftar kosong tetap disimpan: bulan itu memang tidak punya absensi.
        if (rawList != null) {
          try {
            final records = rawList
                .whereType<Map>()
                .map((item) => _historyItemToDbRow(Map<String, dynamic>.from(item)))
                .toList();
            await AttendanceDatabase.saveHistoryAttendance(records, startDate: startDate, endDate: endDate);
          } catch (e) {
            _logCacheError('riwayat', e);
          }
        }
      }
      return apiResponse;
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  /// Gagal menyimpan cache tidak menggagalkan respons API, tetapi harus terlihat
  /// di log. Rinciannya hanya saat debug: pesan SQLite memuat alamat absensi.
  static void _logCacheError(String what, Object error) {
    debugPrint('[ABSENSI] Gagal menyimpan absensi $what ke SQLite: ${kDebugMode ? error : error.runtimeType}');
  }

  /// Konversi item `shifts_today` dari API menjadi baris SQLite.
  /// Kolom `payload` menyimpan snapshot JSON penuh agar cache offline
  /// setara dengan respons API (termasuk objek shift bersarang).
  static Map<String, dynamic> _apiItemToDbRow(Map<String, dynamic> item, Map<String, dynamic> envelope) {
    final shift = item['shift'] is Map ? item['shift'] as Map : null;
    final dateStr = (item['attendance_date'] ?? item['date'] ?? envelope['today_date'] ?? '').toString();
    final cleanDate = dateStr.split('T').first.split(' ').first.trim();
    final rawId = item['id']?.toString() ?? item['uuid']?.toString() ?? item['attendance_id']?.toString() ?? '';
    final id = rawId.isNotEmpty
        ? rawId
        : 'sched-${shift?['id'] ?? item['shift_id'] ?? 'unknown'}-$cleanDate';
    final clockIn = (item['clock_in'] ?? item['in_time'] ?? item['check_in'])?.toString();
    final clockOut = (item['clock_out'] ?? item['out_time'] ?? item['check_out'])?.toString();
    final isClockedIn = item['is_clocked_in'] == true || (clockIn != null && clockIn.isNotEmpty && clockIn != '-' && clockIn != '--:--');
    final isClockedOut = item['is_clocked_out'] == true || (clockOut != null && clockOut.isNotEmpty && clockOut != '-' && clockOut != '--:--');

    return {
      'id': id,
      'employee_id': item['employee_id']?.toString() ?? envelope['employee_id']?.toString() ?? '',
      'shift_id': shift?['id'] ?? item['shift_id'],
      'attendance_date': cleanDate,
      'clock_in': clockIn,
      'clock_out': clockOut,
      'clock_in_address': (item['clock_in_address'] ?? item['in_address'] ?? item['address'])?.toString(),
      'clock_out_address': (item['clock_out_address'] ?? item['out_address'])?.toString(),
      'break_start': (item['actual_break_start'] ?? item['break_start'] ?? item['break_start_time'])?.toString(),
      'break_end': (item['actual_break_end'] ?? item['break_end'] ?? item['break_end_time'])?.toString(),
      'break_record': (item['actual_break_start'] != null || item['break_start_time'] != null)
          ? jsonEncode({
              'start_time': item['actual_break_start'] ?? item['break_start_time'],
              'end_time': item['actual_break_end'] ?? item['break_end_time'],
            })
          : null,
      'status': item['status']?.toString() ?? (isClockedIn ? 'present' : 'pending'),
      'is_late': item['is_late'] == true || item['is_late'] == 1 ? 1 : 0,
      'is_early': item['is_early'] == true || item['is_early'] == 1 ? 1 : 0,
      'work_minutes': item['work_duration_min'] ?? item['work_minutes'] ?? item['work_duration_minutes'],
      'is_clocked_in': isClockedIn ? 1 : 0,
      'is_clocked_out': isClockedOut ? 1 : 0,
      'payload': jsonEncode(item),
    };
  }

  /// Konversi item riwayat API menjadi baris SQLite (payload = snapshot penuh).
  static Map<String, dynamic> _historyItemToDbRow(Map<String, dynamic> item) {
    final shift = item['shift'] is Map ? item['shift'] as Map : null;
    final dateStr = (item['attendance_date'] ?? item['date'] ?? '').toString();
    final cleanDate = dateStr.split('T').first.split(' ').first.trim();
    final rawId = item['id']?.toString() ?? item['uuid']?.toString() ?? item['attendance_id']?.toString() ?? '';
    final id = rawId.isNotEmpty
        ? rawId
        : 'hist-$cleanDate-${shift?['id'] ?? item['shift_id'] ?? DateTime.now().millisecondsSinceEpoch}';
    final clockIn = (item['clock_in'] ?? item['in_time'] ?? item['check_in'])?.toString();
    final clockOut = (item['clock_out'] ?? item['out_time'] ?? item['check_out'])?.toString();
    final isClockedIn = item['is_clocked_in'] == true || (clockIn != null && clockIn.isNotEmpty && clockIn != '-' && clockIn != '--:--');
    final isClockedOut = item['is_clocked_out'] == true || (clockOut != null && clockOut.isNotEmpty && clockOut != '-' && clockOut != '--:--');

    return {
      'id': id,
      'employee_id': item['employee_id']?.toString() ?? '',
      'shift_id': shift?['id'] ?? item['shift_id'],
      'attendance_date': cleanDate,
      'clock_in': clockIn,
      'clock_out': clockOut,
      'clock_in_address': (item['clock_in_address'] ?? item['in_address'] ?? item['address'])?.toString(),
      'clock_out_address': (item['clock_out_address'] ?? item['out_address'])?.toString(),
      'break_start': (item['actual_break_start'] ?? item['break_start'] ?? item['break_start_time'])?.toString(),
      'break_end': (item['actual_break_end'] ?? item['break_end'] ?? item['break_end_time'])?.toString(),
      'status': item['status']?.toString() ?? (isClockedIn ? 'present' : 'pending'),
      'is_late': item['is_late'] == true || item['is_late'] == 1 ? 1 : 0,
      'is_early': item['is_early'] == true || item['is_early'] == 1 ? 1 : 0,
      'work_minutes': item['work_duration_min'] ?? item['work_minutes'] ?? item['work_duration_minutes'],
      'is_clocked_in': isClockedIn ? 1 : 0,
      'is_clocked_out': isClockedOut ? 1 : 0,
      'payload': jsonEncode(item),
    };
  }

  Future<ApiResponse> clockIn({
    required double lat,
    required double lng,
    required String address,
    required double? gpsAccuracy,
    int? shiftId,
    bool? isFakeGps,
    double? realLat,
    double? realLng,
    String? fakeAppPackage,
    String? fakeAppName,
    String? clockInImageId,
  }) async {
    try {
      // Detail perangkat & jaringan (device, OS, baterai, WiFi, IP, versi app).
      final device = await DeviceInfoService.forAttendance();
      final data = <String, dynamic>{
        'lat': lat,
        'lng': lng,
        'address': address,
        'gps_accuracy': gpsAccuracy,
        ...device,
        'shift_id': ?shiftId,
        'is_fake_gps': ?isFakeGps,
        'real_lat': ?realLat,
        'real_lng': ?realLng,
        'fake_app_package': ?fakeAppPackage,
        'fake_app_name': ?fakeAppName,
        if (clockInImageId != null && clockInImageId.isNotEmpty) 'clock_in_image_id': clockInImageId,
      };
      final response = await _client.dio.post(AppConfig.attendanceClockIn, data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return _clockError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> clockOut({
    required double lat,
    required double lng,
    required String address,
    required double? gpsAccuracy,
    int? shiftId,
    bool? isFakeGps,
    double? realLat,
    double? realLng,
    String? fakeAppPackage,
    String? fakeAppName,
    String? clockOutImageId,
  }) async {
    try {
      // Detail perangkat & jaringan ikut dikirim ke API.
      final device = await DeviceInfoService.forAttendance();
      final data = <String, dynamic>{
        'lat': lat,
        'lng': lng,
        'address': address,
        'gps_accuracy': gpsAccuracy,
        ...device,
        'shift_id': ?shiftId,
        'is_fake_gps': ?isFakeGps,
        'real_lat': ?realLat,
        'real_lng': ?realLng,
        'fake_app_package': ?fakeAppPackage,
        'fake_app_name': ?fakeAppName,
        if (clockOutImageId != null && clockOutImageId.isNotEmpty) 'clock_out_image_id': clockOutImageId,
      };
      final response = await _client.dio.post(AppConfig.attendanceClockOut, data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return _clockError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  static ApiResponse _clockError(DioException error) {
    final body = error.response?.data;
    final serverMessage = body is Map ? (body['message'] ?? body['detail']) : null;
    final details = body is Map ? body['errors'] : null;
    final reference = details is Map ? details['attempt_id'] : null;
    final fallback = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        'Waktu koneksi ke server habis. Periksa status absensi sebelum mencoba lagi.',
      DioExceptionType.connectionError =>
        'Koneksi ke server gagal. Periksa internet, lalu cek status absensi.',
      _ => error.response?.statusCode == 422
          ? 'Data absensi tidak dapat dibaca server. Buka ulang halaman absensi dan coba lagi.'
          : 'Gagal mengirim absensi. Periksa status absensi sebelum mencoba lagi.',
    };
    final message = serverMessage is String && serverMessage.isNotEmpty
        ? serverMessage
        : fallback;
    return ApiResponse(
      success: false,
      code: error.response?.statusCode ?? 500,
      message: reference is String ? '$message\nReferensi: $reference' : message,
    );
  }

  Future<ApiResponse> startBreak({
    required int shiftId,
    required double lat,
    required double lng,
    double? gpsAccuracy,
  }) async {
    try {
      final data = <String, dynamic>{
        'shift_id': shiftId,
        'lat': lat,
        'lng': lng,
        'gps_accuracy': ?gpsAccuracy,
      };
      final response = await _client.dio.post(AppConfig.attendanceBreakStart, data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> finishBreak({
    required int shiftId,
    required double lat,
    required double lng,
    double? gpsAccuracy,
  }) async {
    try {
      final data = <String, dynamic>{
        'shift_id': shiftId,
        'lat': lat,
        'lng': lng,
        'gps_accuracy': ?gpsAccuracy,
      };
      final response = await _client.dio.post(AppConfig.attendanceBreakEnd, data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  /// Titik lokasi absensi (gudang/workshop) untuk halaman peta check-in.
  /// Item: {id, name, type, address, lat, lng, timezone}.
  /// [region]: sertakan titik semua cabang di kota/kabupaten yang sama, hanya untuk dilihat.
  Future<ApiResponse> getAttendanceLocations({bool region = false}) async {
    try {
      final response = await _client.dio.get(
        AppConfig.attendanceLocations,
        queryParameters: region ? {'scope': 'wilayah'} : null,
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse.fromDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  /// Cek titik sebelum formulir dibuka: 409 bila sudah ada titik absensi dalam 20 meter.
  Future<ApiResponse> checkLocation({required double lat, required double lng}) async {
    try {
      final response = await _client.dio.post(
        AppConfig.attendanceCheckLocation,
        data: {'lat': lat, 'lng': lng},
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse.fromDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  /// Ajukan titik lokasi absensi baru dari halaman peta Titik Absen.
  /// Backend auto-fill id_organisasi/id_wilayah/id_cabang/timezone dari
  /// employee bila parameter id tidak dikirim.
  Future<ApiResponse> requestLocation({
    required double lat,
    required double lng,
    required String namaLokasi,
    required String pic,
    required String phone,
    String? address,
    double radius = AppConfig.defaultAttendanceRadius,
    String? keterangan,
    double? gpsAccuracy,
    dynamic idOrganisasi,
    String? idWilayah,
    String? idCabang,
  }) async {
    try {
      final data = <String, dynamic>{
        'lat': lat,
        'lng': lng,
        'nama_lokasi': namaLokasi,
        'pic': pic,
        'phone': phone,
        'radius': radius,
        if (address != null && address.isNotEmpty) 'address': address,
        if (keterangan != null && keterangan.isNotEmpty) 'keterangan': keterangan,
        'gps_accuracy': ?gpsAccuracy,
        'id_organisasi': ?idOrganisasi,
        'id_wilayah': ?idWilayah,
        'id_cabang': ?idCabang,
      };
      final response = await _client.dio.post(AppConfig.attendanceRequestLocation, data: data);
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return ApiResponse.fromDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }
}

final attendanceService = AttendanceService();
