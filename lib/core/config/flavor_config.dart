import 'package:flutter/services.dart' show appFlavor;

/// Mode identitas login yang dipakai aplikasi.
///
/// - [contact] : aplikasi umum (Anvieo ESS). Username wajib No. HP atau email,
///   karena satu aplikasi dipakai banyak tenant sehingga identifier harus unik
///   lintas-tenant.
/// - [nik]     : aplikasi whitelabel per perusahaan. Tenant sudah terkunci oleh
///   API key-nya, jadi login cukup dengan NIK yang terbiasa dipakai karyawan.
enum LoginMode { contact, nik }

/// Konfigurasi per "edisi" aplikasi (flavor) dari satu codebase.
///
/// Edisi ditentukan, berurutan:
///   1. `--dart-define=APP_EDITION=<edisi>` (berlaku di Android maupun iOS, dan
///      biasa diisi lewat `--dart-define-from-file`),
///   2. flavor build Flutter (`--flavor <edisi>`, dibaca lewat [appFlavor]),
///   3. default `umum`.
///
/// Hanya API key yang rahasia dan diinjeksikan saat build; branding dan mode
/// login cukup dipetakan di sini supaya binary-nya sama untuk semua edisi.
class FlavorConfig {
  FlavorConfig._();

  static const String _envEdition = String.fromEnvironment('APP_EDITION');

  /// Slug edisi aktif, mis. `umum` atau `kopel`.
  static String get edition {
    if (_envEdition.isNotEmpty) return _envEdition;
    return appFlavor ?? 'umum';
  }

  static bool get isWhitelabel => edition != 'umum';

  static LoginMode get loginMode =>
      edition == 'kopel' ? LoginMode.nik : LoginMode.contact;

  /// Nama aplikasi yang ditampilkan di dalam UI (label home screen diatur
  /// native per flavor di Android / per target di iOS).
  static String get appName {
    switch (edition) {
      case 'kopel':
        return 'Presensi KBM';
      default:
        return 'Anvieo ESS';
    }
  }

  /// Logo yang dipakai di splash dan halaman login (sebelum logo tenant dari
  /// server tersedia).
  static String get logoAsset {
    switch (edition) {
      case 'kopel':
        return 'assets/images/kopel-logo.png';
      default:
        return 'assets/images/logo-anvieo.png';
    }
  }

  /// Schema tenant tetap untuk edisi whitelabel (tenant sudah terkunci oleh
  /// API key perusahaan). `null` untuk edisi umum, yang menentukan tenant dari
  /// server saat login pertama memakai No. HP / email.
  static String? get tenantSchema {
    switch (edition) {
      case 'kopel':
        return 'tenant_kopel';
      default:
        return null;
    }
  }

  /// Placeholder field username di halaman login.
  static String get loginHint =>
      loginMode == LoginMode.nik ? 'NIK' : 'No. HP atau email';

  /// Pesan validasi saat field username kosong.
  static String get loginEmptyError =>
      loginMode == LoginMode.nik ? 'Isi NIK' : 'Isi No. HP atau email';
}
