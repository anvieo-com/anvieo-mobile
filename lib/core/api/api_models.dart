import 'package:dio/dio.dart';

class ApiResponse<T> {
  final bool success;
  final int code;
  final String message;
  final T? data;
  final Map<String, dynamic>? meta;
  /// Field `errors` dari server (mis. info perangkat saat akun terikat di
  /// perangkat lain / diambil alih).
  final Map<String, dynamic>? errors;

  ApiResponse({
    required this.success,
    required this.code,
    required this.message,
    this.data,
    this.meta,
    this.errors,
  });

  factory ApiResponse.fromJson(Map<String, dynamic> json, T Function(Map<String, dynamic>)? fromData) {
    return ApiResponse(
      success: json['success'] ?? false,
      code: json['code'] ?? 0,
      message: json['message'] ?? '',
      data: json['data'] != null && fromData != null ? fromData(json['data']) : json['data'],
      meta: json['meta'] is Map<String, dynamic> ? json['meta'] : null,
      errors: json['errors'] is Map<String, dynamic> ? json['errors'] : null,
    );
  }

  /// Permintaan gagal: pesan penolakan dari server, atau keterangan koneksi.
  factory ApiResponse.fromDioError(DioException e) {
    final body = e.response?.data;
    // Penolakan sesi memakai `detail`, jawaban lain memakai `message`.
    final reason = body is Map ? body['message'] ?? body['detail'] : null;
    final message = reason is String ? reason : '';
    return ApiResponse(
      success: false,
      code: e.response?.statusCode ?? 500,
      message: message.isNotEmpty
          ? message
          : e.response == null
              ? 'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.'
              : 'Server menolak permintaan (kode ${e.response!.statusCode}).',
    );
  }

  /// Info perangkat yang sedang memakai akun, bila server mengirimkannya
  /// di dalam `errors.device`.
  BoundDeviceInfo? get boundDevice {
    final device = errors?['device'];
    return device is Map<String, dynamic> ? BoundDeviceInfo.fromJson(device) : null;
  }

  /// Alasan terstruktur dari server: `bound_other_device`, `session_taken_over`, dll.
  String? get reason => errors?['reason']?.toString();
}

/// Ringkasan perangkat yang terikat ke akun (ditampilkan di modal ambil-alih
/// dan pemberitahuan "akun dipakai di perangkat lain").
class BoundDeviceInfo {
  final String? deviceModel;
  final String? osName;
  final String? osVersion;
  final String? appVersion;
  final String? lastSeenAt;

  BoundDeviceInfo({
    this.deviceModel,
    this.osName,
    this.osVersion,
    this.appVersion,
    this.lastSeenAt,
  });

  factory BoundDeviceInfo.fromJson(Map<String, dynamic> json) {
    return BoundDeviceInfo(
      deviceModel: json['device_model']?.toString(),
      osName: json['os_name']?.toString(),
      osVersion: json['os_version']?.toString(),
      appVersion: json['app_version']?.toString(),
      // Login mengirim `last_login_at`/`device_bound_at`; takeover mengirim `taken_over_at`.
      lastSeenAt: (json['taken_over_at'] ?? json['last_login_at'] ?? json['device_bound_at'])?.toString(),
    );
  }

  /// "Samsung SM-A515 · Android 14"
  String get deviceLabel {
    final model = (deviceModel == null || deviceModel!.trim().isEmpty) ? 'Perangkat tidak dikenal' : deviceModel!.trim();
    final os = [osName, osVersion].where((e) => e != null && e.trim().isNotEmpty).join(' ');
    return os.isEmpty ? model : '$model · $os';
  }
}

final RegExp _tenantSchemaPattern = RegExp(r'^tenant_[a-z0-9_]+$');

bool isValidTenantSchema(String? schema) =>
    schema != null && _tenantSchemaPattern.hasMatch(schema);

class LoginRequest {
  final String username;
  final String password;
  final DeviceInfoRequest deviceInfo;
  final String? tenantSchema;

  /// Ambil alih akun dari perangkat yang sedang terikat (perangkat lama keluar).
  final bool forceTakeover;

  LoginRequest({
    required this.username,
    required this.password,
    required this.deviceInfo,
    this.tenantSchema,
    this.forceTakeover = false,
  });

  Map<String, dynamic> toJson() => {
    'username': username,
    'password': password,
    'device_info': deviceInfo.toJson(),
    if (isValidTenantSchema(tenantSchema)) 'tenant_schema': tenantSchema,
    if (forceTakeover) 'force_takeover': true,
  };
}

class ActivateRequest {
  final String phoneNumber;
  final String nik;
  final DeviceInfoRequest deviceInfo;

  ActivateRequest({
    required this.phoneNumber,
    required this.nik,
    required this.deviceInfo,
  });

  Map<String, dynamic> toJson() => {
    'phone_number': phoneNumber,
    'nik': nik,
    'device_info': deviceInfo.toJson(),
  };
}

class RegisterRequest {
  final String activationToken;
  final String username;
  final String password;
  final String? email;
  final DeviceInfoRequest deviceInfo;
  final String tenantSchema;

  RegisterRequest({
    required this.activationToken,
    required this.username,
    required this.password,
    this.email,
    required this.deviceInfo,
    required this.tenantSchema,
  });

  Map<String, dynamic> toJson() {
    final contactEmail = email?.trim() ?? '';
    return {
      'activation_token': activationToken,
      'username': username,
      'password': password,
      if (contactEmail.isNotEmpty) 'email': contactEmail,
      'device_info': deviceInfo.toJson(),
      'tenant_schema': tenantSchema,
    };
  }
}

class DeviceInfoRequest {
  final String deviceId;
  final String deviceModel;
  final String osName;
  final String osVersion;
  final String sdkVersion;
  final String appVersion;

  DeviceInfoRequest({
    required this.deviceId,
    required this.deviceModel,
    required this.osName,
    required this.osVersion,
    required this.sdkVersion,
    required this.appVersion,
  });

  Map<String, dynamic> toJson() => {
    'device_id': deviceId,
    'device_model': deviceModel,
    'os_name': osName,
    'os_version': osVersion,
    'sdk_version': sdkVersion,
    'app_version': appVersion,
  };
}

class LoginResponseData {
  final int userId;
  final String employeeId;
  final String? empNumber;
  final String? name;
  final String username;
  final String? tenantSchema;
  final bool isActivated;
  final bool isRegistered;
  final bool faceRegistered;
  final bool deviceBound;

  /// Password baru direset HR: server menolak semua permintaan sampai diganti.
  final bool mustChangePassword;
  final String? avatar;
  final Map<String, dynamic>? unitBisnis;
  final Map<String, dynamic>? wilayah;
  final Map<String, dynamic>? cabang;
  final Map<String, dynamic>? gudang;
  final TokenData? token;

  LoginResponseData({
    required this.userId,
    required this.employeeId,
    this.empNumber,
    this.name,
    required this.username,
    this.tenantSchema,
    required this.isActivated,
    required this.isRegistered,
    required this.faceRegistered,
    required this.deviceBound,
    this.mustChangePassword = false,
    this.avatar,
    this.unitBisnis,
    this.wilayah,
    this.cabang,
    this.gudang,
    this.token,
  });

  factory LoginResponseData.fromJson(Map<String, dynamic> json) {
    return LoginResponseData(
      userId: json['user_id'] is int
          ? json['user_id']
          : int.tryParse(json['user_id']?.toString() ?? '0') ?? 0,
      employeeId: json['employee_id']?.toString() ?? '',
      empNumber: json['emp_number']?.toString(),
      name: json['name']?.toString(),
      username: json['username']?.toString() ?? '',
      tenantSchema: json['tenant_schema']?.toString(),
      isActivated: json['is_activated'] == true || json['is_activated'] == 1,
      isRegistered: json['is_registered'] == true || json['is_registered'] == 1,
      faceRegistered: json['face_registered'] == true || json['face_registered'] == 1,
      deviceBound: json['device_bound'] == true || json['device_bound'] == 1,
      mustChangePassword: json['must_change_password'] == true,
      avatar: json['avatar']?.toString(),
      unitBisnis: json['unit_bisnis'] is Map<String, dynamic> ? json['unit_bisnis'] : null,
      wilayah: json['wilayah'] is Map<String, dynamic> ? json['wilayah'] : null,
      cabang: json['cabang'] is Map<String, dynamic> ? json['cabang'] : null,
      gudang: json['gudang'] is Map<String, dynamic> ? json['gudang'] : null,
      token: json['token'] != null && json['token'] is Map<String, dynamic>
          ? TokenData.fromJson(json['token'])
          : null,
    );
  }
}

class TokenData {
  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresIn;

  TokenData({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresIn,
  });

  factory TokenData.fromJson(Map<String, dynamic> json) {
    return TokenData(
      accessToken: json['access_token']?.toString() ?? '',
      refreshToken: json['refresh_token']?.toString() ?? '',
      tokenType: json['token_type']?.toString() ?? 'bearer',
      expiresIn: json['expires_in'] is int
          ? json['expires_in']
          : int.tryParse(json['expires_in']?.toString() ?? '0') ?? 0,
    );
  }
}

class TenantInfo {
  final String id;
  final String name;
  final String? slug;
  final String? domain;
  final String? status;
  final String? timezone;
  final String? locale;
  final String? currency;
  final String? address;
  final String? phone;
  final String? email;
  final String? website;
  final String? legalName;
  final String? logo;
  final String? logoUrl;
  final String? taxId;
  final String? taxSignerName;
  final String? taxSignerNpwp;
  final String? taxKlu;
  final String? taxKpp;
  final String? nppBpjsTk;
  final String? kodeBpjsKes;

  TenantInfo({
    required this.id,
    required this.name,
    this.slug,
    this.domain,
    this.status,
    this.timezone,
    this.locale,
    this.currency,
    this.address,
    this.phone,
    this.email,
    this.website,
    this.legalName,
    this.logo,
    this.logoUrl,
    this.taxId,
    this.taxSignerName,
    this.taxSignerNpwp,
    this.taxKlu,
    this.taxKpp,
    this.nppBpjsTk,
    this.kodeBpjsKes,
  });

  factory TenantInfo.fromJson(Map<String, dynamic> json) {
    return TenantInfo(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      slug: json['slug'],
      domain: json['domain'],
      status: json['status'],
      timezone: json['timezone'],
      locale: json['locale'],
      currency: json['currency'],
      address: json['address'],
      phone: json['phone'],
      email: json['email'],
      website: json['website'],
      legalName: json['legal_name'],
      logo: json['logo'],
      logoUrl: json['logo_url'],
      taxId: json['tax_id'],
      taxSignerName: json['tax_signer_name'],
      taxSignerNpwp: json['tax_signer_npwp'],
      taxKlu: json['tax_klu'],
      taxKpp: json['tax_kpp'],
      nppBpjsTk: json['npp_bpjs_tk'],
      kodeBpjsKes: json['kode_bpjs_kes'],
    );
  }
}
