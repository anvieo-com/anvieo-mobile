import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

class DeviceInfoService {
  static const _channel = MethodChannel('com.anvieo/device_info');
  static const _timeout = Duration(milliseconds: 900);

  static Future<T?> _read<T>(Future<T?> Function() read) async {
    try {
      return await read().timeout(_timeout);
    } catch (_) {
      return null;
    }
  }

  /// Ambil snapshot baru setiap check-in/out. Pembacaan opsional berjalan
  /// paralel dan kegagalannya tidak menghentikan pengiriman absensi.
  static Future<Map<String, dynamic>> forAttendance() async {
    final capturedAt = DateTime.now();
    final deviceFuture = _read(_device);
    final versionFuture = _read(PackageInfo.fromPlatform);
    final powerFuture = _read(
      () => _channel.invokeMapMethod<String, dynamic>('getPowerInfo'),
    );
    final networkFuture = _read(
      () => _channel.invokeMapMethod<String, dynamic>('getNetworkInfo'),
    );
    final connectivityFuture = _read(() => Connectivity().checkConnectivity());
    final locationFuture = _read(_locationSettings);

    final net = await networkFuture ?? {};
    final connectivity = await connectivityFuture;
    final power = await powerFuture ?? {};
    final device = await deviceFuture ?? {};
    final pkg = await versionFuture;
    final location = await locationFuture ?? {};
    final connection =
        _string(net['connection_type'], 50) ?? _connectionType(connectivity);
    final isWifi = connection == 'WiFi';
    final isMobile = connection == 'Mobile Data';
    final wifiIp = isWifi ? await _read(() => NetworkInfo().getWifiIP()) : null;

    final ssid = isWifi ? _string(net['wifi_ssid'], 255) : null;
    final bssid = isWifi ? _string(net['wifi_bssid'], 64) : null;
    final carrier = isMobile ? _string(net['carrier_name'], 100) : null;
    final radio = isMobile ? _string(net['network_type_name'], 30) : null;
    final wifiDbm = isWifi ? _int(net['wifi_rssi'], -126, -1) : null;
    final cellularDbm = isMobile ? _int(net['cellular_dbm'], -160, -1) : null;
    final dbm = wifiDbm ?? cellularDbm;
    final signalLevel = _int(
      net[isWifi ? 'wifi_signal_level' : 'cellular_signal_level'],
      0,
      4,
    );
    final battery = _int(
      power['battery_level'] ?? net['battery_level'],
      0,
      100,
    );

    final diagnostics = <String, dynamic>{
      'captured_at': capturedAt.toUtc().toIso8601String(),
      'utc_offset_minutes': capturedAt.timeZoneOffset.inMinutes,
      'physical_device': device.remove('physical_device'),
      'battery_state': _string(power['battery_state'], 32),
      'battery_temperature_celsius': power['battery_temperature_celsius'],
      'power_save_mode': power['power_save_mode'],
      'transports': connectivity?.map((item) => item.name).toList(),
      'internet_validated': net['internet_validated'],
      'captive_portal': net['captive_portal'],
      'metered': net['metered'],
      'downstream_kbps': _int(net['downstream_bandwidth'], 1, 2147483647),
      'upstream_kbps': _int(net['upstream_bandwidth'], 1, 2147483647),
      'wifi_link_speed_mbps': _int(net['wifi_link_speed'], 1, 2147483647),
      'wifi_frequency_mhz': _int(net['wifi_frequency'], 1, 100000),
      'cellular_operator': carrier,
      'cellular_network_type': radio,
      'signal_source': wifiDbm != null
          ? 'wifi_rssi'
          : cellularDbm != null
          ? _string(net['cellular_signal_metric'], 32) ?? 'cellular_dbm'
          : null,
      'signal_level': signalLevel,
      'signal_status': dbm != null || signalLevel != null
          ? 'reported'
          : Platform.isIOS
          ? 'unsupported'
          : 'unavailable',
      ...location,
    }..removeWhere((_, value) => value == null);

    return <String, dynamic>{
      ...device,
      'os': Platform.operatingSystem,
      'app_version': pkg == null
          ? null
          : _string('${pkg.version}+${pkg.buildNumber}', 32),
      'battery': battery,
      'signal_strength': dbm,
      'wifi_ssid': ssid,
      'wifi_bssid': bssid,
      'network_type': _string([?connection, ?radio].join(' '), 50),
      'ip_address': _string(wifiIp, 64),
      'signal_name': _string(ssid ?? carrier ?? connection, 100),
      'signal_ssid': ssid,
      // Kolom kompatibilitas ini menyatakan RSSI Wi-Fi saja.
      'signal_rssi': wifiDbm?.toString(),
      'device_diagnostics': diagnostics,
    }..removeWhere((_, value) => value == null);
  }

  static Future<Map<String, dynamic>> _device() async {
    final plugin = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final android = await plugin.androidInfo;
      return {
        'device_id': _string(android.id, 255),
        'device': _string(android.model, 100),
        'device_name': _string('${android.manufacturer} ${android.model}', 100),
        'os_version': _string(
          'Android ${android.version.release} (SDK ${android.version.sdkInt})',
          50,
        ),
        'physical_device': android.isPhysicalDevice,
      };
    }
    if (Platform.isIOS) {
      final ios = await plugin.iosInfo;
      return {
        'device_id': _string(ios.identifierForVendor, 255),
        'device': _string(ios.utsname.machine, 100),
        'device_name': _string(ios.model, 100),
        'os_version': _string('${ios.systemName} ${ios.systemVersion}', 50),
        'physical_device': ios.isPhysicalDevice,
      };
    }
    return {};
  }

  static Future<Map<String, dynamic>> _locationSettings() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    final permission = await Geolocator.checkPermission();
    final hasPermission =
        permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
    final precision = enabled && hasPermission
        ? await _read(Geolocator.getLocationAccuracy)
        : null;
    return {
      'location_enabled': enabled,
      'location_permission': permission.name,
      'location_precision': precision?.name,
    };
  }

  static String? _connectionType(List<ConnectivityResult>? values) {
    if (values == null || values.isEmpty) return null;
    if (values.contains(ConnectivityResult.vpn)) return 'VPN';
    if (values.contains(ConnectivityResult.wifi)) return 'WiFi';
    if (values.contains(ConnectivityResult.mobile)) return 'Mobile Data';
    if (values.contains(ConnectivityResult.ethernet)) return 'Ethernet';
    return values.contains(ConnectivityResult.none)
        ? 'Tidak Ada Koneksi'
        : 'Lainnya';
  }

  static String? _string(Object? value, int maxLength) {
    if (value is! String) return null;
    final trimmed = value.replaceAll('\u0000', '').trim();
    if (trimmed.isEmpty ||
        trimmed == '<unknown ssid>' ||
        trimmed == 'Memerlukan Izin' ||
        trimmed == 'Tidak Diketahui') {
      return null;
    }
    return String.fromCharCodes(trimmed.runes.take(maxLength));
  }

  static int? _int(Object? value, int min, int max) =>
      value is int && value >= min && value <= max ? value : null;
}
