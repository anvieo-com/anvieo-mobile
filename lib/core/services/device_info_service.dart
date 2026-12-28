import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Mengumpulkan detail perangkat & jaringan untuk dikirim ke API absensi.
///
/// Sumber data sama dengan info sheet halaman login:
/// - device_info_plus → brand/model/manufacturer/OS version/device id
/// - MethodChannel `com.anvieo/device_info` (native) → baterai, WiFi
///   SSID/BSSID/RSSI/link speed/frequency, tipe koneksi, carrier, bandwidth
/// - network_info_plus → fallback SSID/IP
/// - package_info_plus → versi aplikasi
class DeviceInfoService {
  static const MethodChannel _channel = MethodChannel('com.anvieo/device_info');

  static Map<String, dynamic>? _cache;
  static DateTime? _cachedAt;
  static const Duration _cacheDuration = Duration(seconds: 60);

  /// Kumpulkan detail perangkat & jaringan untuk payload absensi:
  /// device_id, os, os_version, device (model), device_name, battery,
  /// signal_strength (wifi rssi dBm), network_type, wifi_ssid, wifi_bssid,
  /// ip_address, app_version. Hasil di-cache 60 detik agar pengambilan
  /// info jaringan (native) tidak berulang tiap absen.
  static Future<Map<String, dynamic>> collect({bool force = false}) async {
    if (!force &&
        _cache != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < _cacheDuration) {
      return Map<String, dynamic>.from(_cache!);
    }

    final info = <String, dynamic>{};

    // ── Device + OS (device_info_plus) ──
    final deviceInfoPlugin = DeviceInfoPlugin();
    try {
      if (Platform.isAndroid) {
        final a = await deviceInfoPlugin.androidInfo;
        info['device_id'] = a.id;
        info['os'] = 'android';
        info['os_version'] = 'Android ${a.version.release} (SDK ${a.version.sdkInt})';
        info['device'] = a.model;
        info['device_name'] = '${a.manufacturer} ${a.model}'.trim();
      } else if (Platform.isIOS) {
        final ios = await deviceInfoPlugin.iosInfo;
        info['device_id'] = ios.identifierForVendor;
        info['os'] = 'ios';
        info['os_version'] = '${ios.systemName} ${ios.systemVersion}';
        info['device'] = ios.utsname.machine;
        info['device_name'] = ios.name;
      } else {
        info['os'] = Platform.operatingSystem;
        info['os_version'] = Platform.operatingSystemVersion;
      }
    } catch (_) {}

    // ── App version ──
    try {
      final pkg = await PackageInfo.fromPlatform();
      info['app_version'] = '${pkg.version}+${pkg.buildNumber}';
    } catch (_) {}

    // ── Jaringan + baterai via native channel (akurat: SSID, BSSID,
    //    RSSI, tipe jaringan seluler, dll.) ──
    try {
      final net = await _channel.invokeMethod<Map>('getNetworkInfo');
      if (net != null) {
        info['network_type'] = net['connection_type']?.toString();
        if (net['network_type_name'] != null) {
          info['network_type'] =
              '${net['connection_type'] ?? ''} ${net['network_type_name'] ?? ''}'.trim();
        }
        if (net['carrier_name'] != null) info['carrier'] = net['carrier_name'];

        final ssid = net['wifi_ssid']?.toString();
        if (ssid != null && ssid.isNotEmpty && ssid != '<unknown ssid>') {
          info['wifi_ssid'] = ssid.replaceAll('"', '');
        }
        info['wifi_bssid'] = net['wifi_bssid']?.toString();
        info['wifi_link_speed'] = net['wifi_link_speed'];
        info['wifi_frequency'] = net['wifi_frequency'];
        info['signal_label'] = net['wifi_signal_label'];

        final rssi = net['wifi_rssi'];
        if (rssi is int) {
          info['signal_strength'] = rssi;
          info['signal_rssi'] = rssi.toString();
        }

        // Nama sinyal/koneksi aktif: SSID WiFi, atau operator seluler.
        if (info['wifi_ssid'] != null) {
          info['signal_name'] = info['wifi_ssid'];
          info['signal_ssid'] = info['wifi_ssid'];
        } else if (net['carrier_name'] != null) {
          info['signal_name'] = net['carrier_name'];
        } else {
          info['signal_name'] = net['connection_type']?.toString();
        }

        final battery = net['battery_level'];
        if (battery is int && battery >= 0 && battery <= 100) {
          info['battery'] = battery;
        }
      }
    } catch (_) {}

    // IP address via network_info_plus.
    try {
      final ip = await NetworkInfo().getWifiIP();
      if (ip != null && ip.isNotEmpty) info['ip_address'] = ip;
    } catch (_) {}

    // Battery fallback (jika native tidak mengirim pada getNetworkInfo).
    if (info['battery'] == null) {
      try {
        final battery = await _channel.invokeMethod<int>('getBatteryLevel');
        if (battery != null && battery >= 0 && battery <= 100) {
          info['battery'] = battery;
        }
      } catch (_) {}
    }

    _cache = info;
    _cachedAt = DateTime.now();
    return Map<String, dynamic>.from(info);
  }

  /// Payload khusus absensi: hanya field yang diterima schema API
  /// (ClockInRequest / ClockOutRequest / BreakAttendanceRequest) — field
  /// lain dibuang agar payload tetap bersih.
  static Future<Map<String, dynamic>> forAttendance() async {
    final info = await collect();
    return {
      if (info['device_id'] != null) 'device_id': info['device_id'],
      if (info['os'] != null) 'os': info['os'],
      if (info['os_version'] != null) 'os_version': info['os_version'],
      if (info['device'] != null) 'device': info['device'],
      if (info['device_name'] != null) 'device_name': info['device_name'],
      if (info['battery'] is int) 'battery': info['battery'],
      if (info['signal_strength'] is int) 'signal_strength': info['signal_strength'],
      if (info['wifi_ssid'] != null) 'wifi_ssid': info['wifi_ssid'],
      if (info['wifi_bssid'] != null) 'wifi_bssid': info['wifi_bssid'],
      if (info['network_type'] != null) 'network_type': info['network_type'],
      if (info['ip_address'] != null) 'ip_address': info['ip_address'],
      if (info['app_version'] != null) 'app_version': info['app_version'],
      if (info['signal_name'] != null) 'signal_name': info['signal_name'],
      if (info['signal_ssid'] != null) 'signal_ssid': info['signal_ssid'],
      if (info['signal_rssi'] != null) 'signal_rssi': info['signal_rssi'],
    };
  }
}
