import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:io';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../config/flavor_config.dart';
import '../api/api_models.dart';
import '../database/user_database.dart';
import '../database/attendance_database.dart';
import '../face/database/face_database.dart';
import '../services/attendance_service.dart';
import '../storage/tenant_storage.dart';

class AuthService {
  final _client = ApiClient.instance;

  Future<DeviceInfoRequest> getDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();

    String deviceId = 'unknown';
    String deviceModel = 'unknown';
    String osName = 'unknown';
    String osVersion = 'unknown';
    String sdkVersion = 'unknown';

    if (Platform.isAndroid) {
      final android = await deviceInfo.androidInfo;
      deviceId = android.id;
      deviceModel = '${android.manufacturer} ${android.model}';
      osName = 'Android';
      osVersion = android.version.release;
      sdkVersion = '${android.version.sdkInt}';
    } else if (Platform.isIOS) {
      final ios = await deviceInfo.iosInfo;
      deviceId = ios.identifierForVendor ?? 'unknown';
      deviceModel = '${ios.name} ${ios.model}';
      osName = 'iOS';
      osVersion = ios.systemVersion;
      sdkVersion = ios.systemVersion;
    }

    return DeviceInfoRequest(
      deviceId: deviceId,
      deviceModel: deviceModel,
      osName: osName,
      osVersion: osVersion,
      sdkVersion: sdkVersion,
      appVersion: AppConfig.appVersion,
    );
  }

  /// Sinkronisasi absensi hari ini ke SQLite untuk kotak biru di Home.
  /// Service getTodayAttendance menyimpan snapshot (shift + status absen)
  /// ke SQLite untuk halaman Home & Riwayat.
  Future<void> _syncTodayAttendance() async {
    try {
      await attendanceService.getTodayAttendance();
    } catch (_) {}
  }

  /// Sinkronisasi status registrasi wajah dari server (/auth/me) ke SQLite.
  /// Diperlukan agar user yang wajahnya sudah terdaftar di server (dari
  /// perangkat lain atau saat aktivasi) tidak diminta mendaftar ulang saat
  /// melakukan absensi. Data /auth/me berbentuk sama dengan data login,
  /// sehingga bisa langsung disimpan ulang ke tabel mst_user.
  Future<void> _refreshFaceStatusFromServer() async {
    try {
      final meRes = await _client.dio.get(AppConfig.me);
      final body = meRes.data;
      if (body is Map && body['success'] == true && body['data'] is Map) {
        final data = Map<String, dynamic>.from(body['data'] as Map);
        await UserDatabase.saveLoginData(data);

        // Sinkronisasi template wajah dari API (/auth/face/templates) ke
        // SQLite: kalau server punya template aktif, tandai flag
        // face_registered = 1 dan buat marker di mst_face_templates
        // (dengan synced_at) supaya hasFaceTemplate() tidak lagi meminta
        // pendaftaran ulang — termasuk setelah logout / ganti perangkat.
        try {
          await syncFaceTemplateFromServer();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Ambil status template wajah dari API (/auth/face/templates), lalu
  /// simpan ke SQLite (marker di mst_face_templates + flag face_registered
  /// di mst_user). Marker di-key pakai emp_number karena validasi check-in
  /// (AttendanceValidator.hasFaceTemplate) mencari template berdasarkan
  /// emp_number, bukan NIK yang diketik saat aktivasi.
  ///
  /// Return true jika server konfirmasi wajah sudah terdaftar.
  Future<bool> syncFaceTemplateFromServer() async {
    final user = await UserDatabase.getUser();
    final nik = (user?['emp_number'] ?? '').toString();
    if (nik.isEmpty) return false;

    final tplRes = await _client.dio.get(AppConfig.faceTemplates);
    final body = tplRes.data;
    if (body is! Map || body['success'] != true || body['data'] is! Map) return false;
    final registered = (body['data'] as Map)['registered'] == true;

    if (registered) {
      final existing = await FaceDatabase.getFaceTemplate(nik);
      if (existing == null) {
        await FaceDatabase.saveFaceTemplate(
          nik: nik,
          embedding: const [],
          livenessScore: 0,
          posesCaptured: 0,
          captureQuality: 0,
          syncedFromServer: true,
        );
      }
    }
    await UserDatabase.updateFaceRegistered(registered);
    return registered;
  }

  /// Salin foto profil dari server ke lokal (dibaca header dan halaman profil).
  /// Akun yang belum punya foto profil memakai [activationPhoto].
  Future<void> _syncAvatar(Uint8List? activationPhoto) async {
    try {
      var avatar = await _client.fetchServerAvatar();
      if (avatar == null && activationPhoto != null) {
        avatar = base64Encode(activationPhoto);
        final synced = await _client.pushServerAvatar(avatar);
        if (!synced) debugPrint('[AUTH] Foto profil aktivasi gagal dikirim ke server');
      }
      await UserDatabase.updateAvatar(avatar ?? '');
    } catch (_) {}
  }

  /// [activationPhoto] = foto wajah depan, hanya diisi oleh alur aktivasi.
  /// [forceTakeover] = ambil alih akun dari perangkat lain yang sedang terikat.
  Future<ApiResponse<LoginResponseData>> login(
    String username,
    String password, {
    Uint8List? activationPhoto,
    bool forceTakeover = false,
  }) async {
    try {
      final deviceInfo = await getDeviceInfo();
      final tenantSchema = FlavorConfig.tenantSchema ?? await _client.getTenantSchema();

      final request = LoginRequest(
        username: username,
        password: password,
        deviceInfo: deviceInfo,
        tenantSchema: tenantSchema,
        forceTakeover: forceTakeover,
      );

      final response = await _client.dio.post(
        AppConfig.login,
        data: request.toJson(),
      );

      final apiResponse = ApiResponse.fromJson(
        response.data,
        (data) => LoginResponseData.fromJson(data),
      );

      // Sesi password sementara tidak disimpan: menutup aplikasi sebelum
      // menggantinya kembali ke halaman login.
      if (apiResponse.success && apiResponse.data?.mustChangePassword != true) {
        final data = apiResponse.data;
        if (data?.token != null) {
          await _client.saveTokens(data!.token!.accessToken, data.token!.refreshToken);
        }
        if (apiResponse.data != null) {
          final raw = response.data['data'] as Map<String, dynamic>;
          await _client.saveUserData(raw);
          await UserDatabase.saveLoginData(raw);
        }

        await _syncAvatar(activationPhoto);

        // Ambil info tenant dan simpan ke local storage
        try {
          final tenantRes = await getTenantInfo();
          if (tenantRes.success && tenantRes.data != null) {
            await TenantStorage.saveTenantInfo(tenantRes.data!);
          }
        } catch (_) {}

        // Sinkronisasi absensi hari ini ke SQLite untuk kotak biru di Home
        await _syncTodayAttendance();
        // Sinkronisasi status registrasi wajah dari server
        await _refreshFaceStatusFromServer();
      }

      return apiResponse;
    } on DioException catch (e) {
      return _handleDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> checkEmployee(String phoneNumber, String nik) async {
    try {
      final response = await _client.dio.post(
        AppConfig.checkEmployee,
        data: {
          'phone_number': phoneNumber,
          'nik': nik,
        },
      );

      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return _handleDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> activate(String phoneNumber, String nik) async {
    try {
      final deviceInfo = await getDeviceInfo();
      final request = ActivateRequest(
        phoneNumber: phoneNumber,
        nik: nik,
        deviceInfo: deviceInfo,
      );

      final response = await _client.dio.post(
        AppConfig.activate,
        data: request.toJson(),
      );

      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return _handleDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse<LoginResponseData>> register(
    String activationToken,
    String username,
    String password,
    String tenantSchema, {
    String? email,
    Uint8List? activationPhoto,
  }) async {
    try {
      final deviceInfo = await getDeviceInfo();
      final request = RegisterRequest(
        activationToken: activationToken,
        username: username,
        password: password,
        deviceInfo: deviceInfo,
        tenantSchema: tenantSchema,
        email: email,
      );

      final response = await _client.dio.post(
        AppConfig.register,
        data: request.toJson(),
      );

      final apiResponse = ApiResponse.fromJson(
        response.data,
        (data) => LoginResponseData.fromJson(data),
      );

      if (apiResponse.success) {
        final data = apiResponse.data;
        if (data?.token != null) {
          await _client.saveTokens(data!.token!.accessToken, data.token!.refreshToken);
        }
        if (response.data['data'] != null) {
          final raw = response.data['data'] as Map<String, dynamic>;
          await _client.saveUserData(raw);
          await UserDatabase.saveLoginData(raw);
        }

        await _syncAvatar(activationPhoto);

        // Ambil info tenant dan simpan ke local storage
        try {
          final tenantRes = await getTenantInfo();
          if (tenantRes.success && tenantRes.data != null) {
            await TenantStorage.saveTenantInfo(tenantRes.data!);
          }
        } catch (_) {}

        // Sinkronisasi absensi hari ini ke SQLite untuk kotak biru di Home
        try {
          await attendanceService.getTodayAttendance();
        } catch (_) {}
      }

      return apiResponse;
    } on DioException catch (e) {
      return _handleDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<void> logout() async {
    try {
      await _client.dio.post(AppConfig.logout);
    } catch (_) {}
    await _client.clearAll();
    await UserDatabase.clearAll();
    await AttendanceDatabase.clearAll();
    await FaceDatabase.clearAll();
  }

  Future<bool> isLoggedIn() async {
    final token = await _client.getAccessToken();
    return token != null && token.isNotEmpty;
  }

  /// Memeriksa status login saat aplikasi baru dibuka:
  /// - Cek apakah ada data user di SQLite
  /// - Jika ada, coba refresh token
  /// - Jika token valid/refreshed: return true (masuk halaman utama)
  /// - Jika token expired/invalid: hapus data SQLite & secure storage (local storage tenant tidak dihapus), return false
  Future<bool> checkAuthOnStartup() async {
    try {
      // 1. Cek apakah ada data user di SQLite
      final user = await UserDatabase.getUser();
      if (user == null) {
        return false;
      }

      // 2. Cek refresh token di storage
      final refreshToken = await _client.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        await _client.clearAll();
        await UserDatabase.clearAll();
        await AttendanceDatabase.clearAll();
        await FaceDatabase.clearAll();
        return false;
      }

      // 3. Coba refresh token untuk memastikan token aktif dan valid.
      //    Outcome dibedakan: token INVALID → logout; jaringan MATI → tetap
      //    masuk aplikasi dengan data cache SQLite (jangan hapus apa pun).
      final outcome = await _client.refreshTokenOutcome();
      if (outcome == RefreshOutcome.success) {
        try {
          final tenantRes = await getTenantInfo();
          if (tenantRes.success && tenantRes.data != null) {
            await TenantStorage.saveTenantInfo(tenantRes.data!);
          }
        } catch (_) {}

        // Sinkronisasi absensi hari ini ke SQLite untuk kotak biru di Home
        await _syncTodayAttendance();
        // Sinkronisasi status registrasi wajah dari server (/auth/me) agar
        // flag face_registered di SQLite selalu terbaru sebelum absensi.
        await _refreshFaceStatusFromServer();

        return true;
      } else if (outcome == RefreshOutcome.networkError) {
        // Tidak ada sinyal / server tidak terjangkau:
        // JANGAN logout dan JANGAN hapus SQLite. Masuk aplikasi memakai
        // data cache; sync ulang akan berjalan saat koneksi kembali.
        return true;
      } else {
        // Token expired / ditolak server: bersihkan SQLite & secure storage
        await _client.clearAll();
        await UserDatabase.clearAll();
        await AttendanceDatabase.clearAll();
        await FaceDatabase.clearAll();
        return false;
      }
    } catch (_) {
      final user = await UserDatabase.getUser();
      return user != null;
    }
  }

  Future<ApiResponse<TenantInfo>> getTenantInfo() async {
    try {
      final response = await _client.dio.get(AppConfig.tenantInfo);
      return ApiResponse.fromJson(
        response.data,
        (data) => TenantInfo.fromJson(data),
      );
    } on DioException catch (e) {
      return ApiResponse(success: false, code: e.response?.statusCode ?? 500, message: e.message ?? 'Error');
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> sendForgotPasswordOtp(String phoneNumber) async {
    try {
      final tenantSchema = FlavorConfig.tenantSchema ?? await _client.getTenantSchema();
      final response = await _client.dio.post(
        AppConfig.forgotPasswordSendOtp,
        data: {
          'phone_number': phoneNumber,
          if (isValidTenantSchema(tenantSchema)) 'tenant_schema': tenantSchema,
        },
      );

      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return _handleDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  Future<ApiResponse> verifyForgotPasswordOtp(String phoneNumber, String otp) async {
    try {
      final tenantSchema = FlavorConfig.tenantSchema ?? await _client.getTenantSchema();
      final response = await _client.dio.post(
        AppConfig.forgotPasswordVerifyOtp,
        data: {
          'phone_number': phoneNumber,
          'otp': otp,
          if (isValidTenantSchema(tenantSchema)) 'tenant_schema': tenantSchema,
        },
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return _handleDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  /// [accessToken] hanya diisi saat mengganti password sementara, karena
  /// sesinya belum disimpan.
  Future<ApiResponse> changePassword(
    String oldPassword,
    String newPassword, {
    String? accessToken,
  }) async {
    try {
      final response = await _client.dio.post(
        AppConfig.changePassword,
        data: {
          'old_password': oldPassword,
          'new_password': newPassword,
        },
        options: accessToken == null
            ? null
            : Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      return ApiResponse.fromJson(response.data, null);
    } on DioException catch (e) {
      return _handleDioError(e);
    } catch (e) {
      return ApiResponse(success: false, code: 500, message: 'Terjadi kesalahan: $e');
    }
  }

  ApiResponse<LoginResponseData> _handleDioError(DioException e) {
    String message = 'Terjadi kesalahan. Periksa koneksi internet Anda.';
    int code = 500;
    Map<String, dynamic>? errors;

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      message = 'Koneksi timeout. Server tidak merespons.';
    } else if (e.type == DioExceptionType.connectionError) {
      message = 'Tidak dapat terhubung ke server (${AppConfig.baseUrl}). Pastikan API berjalan dan device di jaringan yang sama.';
    } else if (e.response?.data != null) {
      try {
        final data = e.response!.data as Map<String, dynamic>;
        message = data['message'] ?? message;
        code = data['code'] ?? e.response!.statusCode ?? 500;
        // Pertahankan `errors` (mis. info perangkat saat akun terikat di
        // perangkat lain) agar UI bisa menampilkan modal ambil-alih.
        if (data['errors'] is Map<String, dynamic>) {
          errors = data['errors'] as Map<String, dynamic>;
        }
      } catch (_) {
        code = e.response!.statusCode ?? 500;
      }
    }

    return ApiResponse(success: false, code: code, message: message, errors: errors);
  }
}

final authService = AuthService();
