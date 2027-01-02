import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Prasyarat yang diperiksa di preloader sebelum pengguna masuk ke halaman login.
enum RequirementKey { internet, gps, location, camera, notification }

/// Hasil pengecekan satu prasyarat beserta cara menuntaskannya.
class RequirementItem {
  final RequirementKey key;
  final String title;
  final String description;

  /// Wajib dipenuhi sebelum boleh lanjut ke login.
  final bool mandatory;

  /// Sudah terpenuhi (koneksi ada / GPS aktif / izin diberikan).
  final bool satisfied;

  /// Izin ditolak permanen: meminta ulang tidak lagi memunculkan dialog,
  /// pengguna harus mengaktifkannya lewat Pengaturan aplikasi.
  final bool needsSettings;

  const RequirementItem({
    required this.key,
    required this.title,
    required this.description,
    required this.mandatory,
    required this.satisfied,
    this.needsSettings = false,
  });
}

/// Memeriksa koneksi internet, GPS, dan izin (lokasi, kamera, notifikasi),
/// serta menuntaskan tiap prasyarat (minta izin / buka pengaturan).
///
/// Catatan izin lokasi ditangani lewat `geolocator` agar konsisten dengan
/// seluruh alur absensi; kamera & notifikasi lewat `permission_handler`.
class StartupRequirementsService {
  const StartupRequirementsService();

  /// Item yang WAJIB (memblokir masuk ke login). Notifikasi sengaja opsional.
  static const Set<RequirementKey> mandatoryKeys = {
    RequirementKey.internet,
    RequirementKey.gps,
    RequirementKey.location,
    RequirementKey.camera,
  };

  /// Periksa semua prasyarat dan kembalikan daftarnya berurut.
  Future<List<RequirementItem>> evaluate() async {
    final internet = await _hasInternet();
    final gpsOn = await _isGpsEnabled();

    final locPerm = await _locationPermission();
    final locOk = locPerm == LocationPermission.always ||
        locPerm == LocationPermission.whileInUse;
    final locNeedsSettings = locPerm == LocationPermission.deniedForever;

    final camStatus = await _permissionStatus(Permission.camera);
    final notifStatus = await _permissionStatus(Permission.notification);

    return [
      RequirementItem(
        key: RequirementKey.internet,
        title: 'Koneksi Internet',
        description: internet
            ? 'Terhubung ke internet.'
            : 'Tidak ada koneksi internet. Aktifkan WiFi atau data seluler.',
        mandatory: true,
        satisfied: internet,
      ),
      RequirementItem(
        key: RequirementKey.gps,
        title: 'Lokasi (GPS)',
        description: gpsOn
            ? 'Layanan lokasi aktif.'
            : 'Layanan lokasi (GPS) belum aktif. Nyalakan untuk absensi.',
        mandatory: true,
        satisfied: gpsOn,
      ),
      RequirementItem(
        key: RequirementKey.location,
        title: 'Izin Lokasi',
        description: locOk
            ? 'Izin lokasi diberikan.'
            : (locNeedsSettings
                ? 'Izin lokasi ditolak permanen. Aktifkan lewat Pengaturan.'
                : 'Aplikasi butuh izin lokasi untuk absensi.'),
        mandatory: true,
        satisfied: locOk,
        needsSettings: locNeedsSettings,
      ),
      RequirementItem(
        key: RequirementKey.camera,
        title: 'Izin Kamera',
        description: camStatus.isGranted
            ? 'Izin kamera diberikan.'
            : ((camStatus.isPermanentlyDenied || camStatus.isRestricted)
                ? 'Izin kamera ditolak permanen. Aktifkan lewat Pengaturan.'
                : 'Aplikasi butuh kamera untuk absensi wajah.'),
        mandatory: true,
        satisfied: camStatus.isGranted,
        needsSettings: camStatus.isPermanentlyDenied || camStatus.isRestricted,
      ),
      RequirementItem(
        key: RequirementKey.notification,
        title: 'Izin Notifikasi',
        description: notifStatus.isGranted
            ? 'Izin notifikasi diberikan.'
            : ((notifStatus.isPermanentlyDenied || notifStatus.isRestricted)
                ? 'Notifikasi nonaktif. Aktifkan lewat Pengaturan (opsional).'
                : 'Agar dapat pengingat & informasi (opsional).'),
        mandatory: false,
        satisfied: notifStatus.isGranted,
        needsSettings:
            notifStatus.isPermanentlyDenied || notifStatus.isRestricted,
      ),
    ];
  }

  bool allMandatorySatisfied(List<RequirementItem> items) => items
      .where((e) => mandatoryKeys.contains(e.key))
      .every((e) => e.satisfied);

  /// Tuntaskan satu prasyarat. Mengembalikan `true` bila pengguna dialihkan ke
  /// Pengaturan/Settings sistem (pemanggil sebaiknya memeriksa ulang saat
  /// aplikasi kembali aktif), `false` bila cukup diperiksa ulang di tempat.
  Future<bool> resolve(RequirementItem item) async {
    switch (item.key) {
      case RequirementKey.internet:
        // Tidak bisa menyalakan koneksi dari aplikasi; cukup periksa ulang.
        return false;
      case RequirementKey.gps:
        await Geolocator.openLocationSettings();
        return true;
      case RequirementKey.location:
        if (item.needsSettings) {
          await Geolocator.openAppSettings();
          return true;
        }
        final perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
          return true;
        }
        return false;
      case RequirementKey.camera:
        if (item.needsSettings) {
          await openAppSettings();
          return true;
        }
        final status = await Permission.camera.request();
        if (status.isPermanentlyDenied || status.isRestricted) {
          await openAppSettings();
          return true;
        }
        return false;
      case RequirementKey.notification:
        if (item.needsSettings) {
          await openAppSettings();
          return true;
        }
        final status = await Permission.notification.request();
        if (status.isPermanentlyDenied || status.isRestricted) {
          await openAppSettings();
          return true;
        }
        return false;
    }
  }

  /// Baca status izin dengan aman. Di platform tanpa plugin (web/test) tidak
  /// melempar, melainkan dianggap belum diberikan.
  Future<PermissionStatus> _permissionStatus(Permission permission) async {
    try {
      return await permission.status;
    } catch (_) {
      return PermissionStatus.denied;
    }
  }

  Future<bool> _isGpsEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  Future<LocationPermission> _locationPermission() async {
    try {
      return await Geolocator.checkPermission();
    } catch (_) {
      return LocationPermission.denied;
    }
  }

  /// Ada antarmuka jaringan aktif (WiFi / data seluler / ethernet). Ini deteksi
  /// tingkat koneksi, bukan jaminan jangkauan server; sengaja tidak melakukan
  /// DNS lookup agar tidak salah-tolak di captive portal dan tidak bergantung
  /// jaringan nyata saat pengujian.
  Future<bool> _hasInternet() async {
    try {
      final result = await Connectivity().checkConnectivity();
      return result.isNotEmpty &&
          result.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }
}

const startupRequirementsService = StartupRequirementsService();
