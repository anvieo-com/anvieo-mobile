import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../auth/session_guard.dart';
import 'api_config.dart';

/// Hasil upaya refresh token.
enum RefreshOutcome {
  /// Refresh berhasil, token baru tersimpan.
  success,

  /// Server menolak refresh token (invalid/expired/mismatch) → sesi batal.
  invalid,

  /// Gagal karena jaringan/server tidak terjangkau (tanpa response).
  /// Sesi TIDAK boleh dihapus — aplikasi tetap dipakai offline.
  networkError,
}

class ApiClient {
  static ApiClient? _instance;
  late final Dio _dio;
  final _storage = const FlutterSecureStorage();

  /// Flag extra pada request refresh-token agar interceptor 401
  /// TIDAK memicu refresh lagi (mencegah infinite loop).
  static const String _extraAuthRefresh = '_auth_refresh_call';

  /// True saat proses refresh sedang berjalan; request lain yang kena 401
  /// menunggu hasilnya (single-flight) alih-alih ikut memanggil refresh.
  bool _isRefreshing = false;
  final List<Completer<RefreshOutcome>> _refreshWaiters = [];

  ApiClient._() {
    _dio = Dio(BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: AppConfig.connectTimeout,
      receiveTimeout: AppConfig.receiveTimeout,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: _onRequest,
      onResponse: _onResponse,
      onError: _onError,
    ));

    // Hanya saat debug: log ini memuat password, token, dan API key.
    if (kDebugMode) {
      _dio.interceptors.add(LogInterceptor(
        requestBody: true,
        responseBody: true,
        logPrint: _logPrint,
      ));
    }
  }

  /// Body request/response berisi base64 foto bisa ratusan KB.
  /// Mencetak penuh ke console membuat UI tersendat saat upload foto,
  /// jadi potong saja log-nya.
  void _logPrint(Object obj) {
    final str = obj.toString();
    // ignore: avoid_print
    print('[API] ${str.length > 400 ? '${str.substring(0, 400)}...(${str.length} chars)' : str}');
  }

  static ApiClient get instance {
    _instance ??= ApiClient._();
    return _instance!;
  }

  Dio get dio => _dio;

  /// Dipanggil saat server menolak sesi ini karena passwordnya baru direset HR.
  VoidCallback? onPasswordReset;

  Future<void> _onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    final timestamp = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
    options.headers[AppConfig.apiKeyHeader] = AppConfig.apiKey;
    options.headers[AppConfig.timestampHeader] = timestamp;

    // Request refresh-token tidak memakai Bearer access token (yang lama
    // justru expired) — cegah header basi ikut terkirim.
    // Request yang membawa token sendiri (ganti password sementara) dibiarkan.
    final isRefreshCall = options.extra[_extraAuthRefresh] == true;
    if (!isRefreshCall && !options.headers.containsKey('Authorization')) {
      final token = await _storage.read(key: AppConfig.keyAccessToken);
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }

    handler.next(options);
  }

  void _onResponse(Response response, ResponseInterceptorHandler handler) {
    handler.next(response);
  }

  Future<void> _onError(DioException error, ErrorInterceptorHandler handler) async {
    if (error.response?.headers.value('x-password-change-required') == 'true') {
      onPasswordReset?.call();
    }

    final options = error.requestOptions;

    // Akun diambil alih di perangkat lain: middleware membalas 409 dengan
    // reason `session_taken_over`. Picu penanganan global (keluar ke login)
    // sebagai cadangan bila WebSocket sedang tidak terhubung.
    if (error.response?.statusCode == 409) {
      final data = error.response?.data;
      if (data is Map && data['errors'] is Map &&
          (data['errors'] as Map)['reason'] == 'session_taken_over') {
        final device = (data['errors'] as Map)['device'];
        SessionGuard.revoked(device is Map<String, dynamic> ? device : null);
        handler.next(error);
        return;
      }
    }

    final isAuthError = error.response?.statusCode == 401;
    final isRefreshCall = options.extra[_extraAuthRefresh] == true;
    final alreadyRetried = options.extra['__retried_401'] == true;

    // Refresh-token endpoint itu sendiri 401 → refresh token invalid/expired.
    // JANGAN coba refresh lagi — hentikan loop, bersihkan sesi, teruskan error.
    if (isAuthError && !isRefreshCall && !alreadyRetried) {
      final outcome = await _tryRefreshToken();
      if (outcome == RefreshOutcome.success) {
        final token = await _storage.read(key: AppConfig.keyAccessToken);
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        options.extra['__retried_401'] = true;
        try {
          final response = await _dio.fetch(options);
          handler.resolve(response);
          return;
        } catch (_) {}
      }
      // outcome == invalid → token sudah dihapus oleh _tryRefreshToken,
      //   aplikasi akan kembali ke login pada startup berikutnya.
      // outcome == networkError → TIDAK menghapus apa pun: hanya jaringan
      //   yang bermasalah, sesi tetap dipertahankan (mode offline).
    }
    handler.next(error);
  }

  Future<RefreshOutcome> _tryRefreshToken() async {
    // Single-flight: kalau refresh sudah berjalan, request paralel cukup
    // menunggu hasil yang sama — tidak memicu panggilan tambahan.
    if (_isRefreshing) {
      final waiter = Completer<RefreshOutcome>();
      _refreshWaiters.add(waiter);
      return waiter.future;
    }
    _isRefreshing = true;
    // Default outcome = networkError: tanpa bukti server menolak token,
    // sesi TIDAK boleh dihapus (mis. sinyal hilang saat request).
    RefreshOutcome outcome = RefreshOutcome.networkError;
    try {
      final refreshToken = await _storage.read(key: AppConfig.keyRefreshToken);
      if (refreshToken == null || refreshToken.isEmpty) {
        outcome = RefreshOutcome.invalid;
        return outcome;
      }

      final response = await _dio.post(
        AppConfig.refreshToken,
        data: {'refresh_token': refreshToken},
        options: Options(
          headers: {'Authorization': null},
          extra: {_extraAuthRefresh: true},
        ),
      );

      if (response.data['success'] == true) {
        final data = response.data['data'];
        await _storage.write(key: AppConfig.keyAccessToken, value: data['access_token']);
        await _storage.write(key: AppConfig.keyRefreshToken, value: data['refresh_token']);
        outcome = RefreshOutcome.success;
        return outcome;
      }
      // Server menjawab sukses=false (mis. token mismatch) → sesi memang
      // tidak valid lagi.
      outcome = RefreshOutcome.invalid;
      return outcome;
    } on DioException catch (e) {
      // 401 dari endpoint refresh = refresh token invalid/expired → definitif.
      // Error jaringan (timeout, connection error, tanpa response) BUKAN bukti
      // token salah → networkError, sesi tetap dipertahankan (mode offline).
      outcome = e.response?.statusCode == 401
          ? RefreshOutcome.invalid
          : RefreshOutcome.networkError;
      return outcome;
    } catch (_) {
      outcome = RefreshOutcome.networkError;
      return outcome;
    } finally {
      _isRefreshing = false;
      // Selesaikan semua waiter dengan hasil refresh yang barusan jalan.
      for (final waiter in _refreshWaiters) {
        if (!waiter.isCompleted) waiter.complete(outcome);
      }
      _refreshWaiters.clear();

      // Hapus token HANYA saat server menolak refresh token (invalid).
      // Error jaringan tidak boleh membuang sesi.
      if (outcome == RefreshOutcome.invalid) {
        await _storage.delete(key: AppConfig.keyAccessToken);
        await _storage.delete(key: AppConfig.keyRefreshToken);
      }
    }
  }

  /// Outcome refresh terakhir — dipakai startup check agar bisa membedakan
  /// "token invalid" (logout) vs "tidak ada sinyal" (tetap masuk offline).
  Future<RefreshOutcome> refreshTokenOutcome() => _tryRefreshToken();

  /// true bila refresh berhasil.
  Future<bool> refreshToken() async =>
      await _tryRefreshToken() == RefreshOutcome.success;

  Future<void> saveTokens(String accessToken, String refreshToken) async {
    await _storage.write(key: AppConfig.keyAccessToken, value: accessToken);
    await _storage.write(key: AppConfig.keyRefreshToken, value: refreshToken);
  }

  Future<void> saveUserData(Map<String, dynamic> data) async {
    if (data['user_id'] != null) {
      await _storage.write(key: AppConfig.keyUserId, value: data['user_id'].toString());
    }
    if (data['username'] != null) {
      await _storage.write(key: AppConfig.keyUsername, value: data['username']);
    }
    if (data['employee_id'] != null) {
      await _storage.write(key: AppConfig.keyEmployeeId, value: data['employee_id'].toString());
    }
    if (data['tenant_schema'] != null) {
      await _storage.write(key: AppConfig.keyTenantSchema, value: data['tenant_schema']);
    }
    if (data['avatar'] != null) {
      await _storage.write(key: 'avatar', value: data['avatar']);
    }
    if (data['unit_bisnis'] != null) {
      await _storage.write(key: AppConfig.keyUnitBisnisNama, value: data['unit_bisnis']['nama'] ?? '');
      await _storage.write(key: AppConfig.keyUnitBisnisId, value: data['unit_bisnis']['id']?.toString() ?? '');
    }
    if (data['wilayah'] != null) {
      await _storage.write(key: 'wilayah_nama', value: data['wilayah']['nama'] ?? '');
      await _storage.write(key: AppConfig.keyWilayahId, value: data['wilayah']['id']?.toString() ?? '');
    }
    if (data['cabang'] != null) {
      await _storage.write(key: AppConfig.keyCabangNama, value: data['cabang']['nama'] ?? '');
      await _storage.write(key: AppConfig.keyCabangId, value: data['cabang']['id']?.toString() ?? '');
    }
    if (data['gudang'] != null) {
      await _storage.write(key: AppConfig.keyGudangNama, value: data['gudang']['nama'] ?? '');
    }
  }

  Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  /// Mengembalikan avatar server, atau null jika server tidak punya avatar.
  /// Error jaringan/auth TIDAK ditelan di sini — dilempar agar pemanggil
  /// bisa membedakan "server kosong" vs "gagal sinkron".
  Future<String?> fetchServerAvatar() async {
    final response = await _dio.get(AppConfig.avatar);
    if (response.data['success'] == true) {
      final data = response.data['data'];
      final avatar = data is Map<String, dynamic> ? data['avatar'] : null;
      if (avatar is String && avatar.trim().isNotEmpty) {
        return avatar;
      }
    }
    return null;
  }

  Future<bool> pushServerAvatar(String? base64) async {
    try {
      final response = await _dio.put(
        AppConfig.avatar,
        data: {'avatar': (base64 == null || base64.trim().isEmpty) ? null : base64},
      );
      return response.data['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> getAccessToken() => _storage.read(key: AppConfig.keyAccessToken);
  Future<String?> getRefreshToken() => _storage.read(key: AppConfig.keyRefreshToken);
  Future<String?> getUsername() => _storage.read(key: AppConfig.keyUsername);
  Future<String?> getTenantSchema() => _storage.read(key: AppConfig.keyTenantSchema);
  Future<String?> getCabangNama() => _storage.read(key: AppConfig.keyCabangNama);
}
