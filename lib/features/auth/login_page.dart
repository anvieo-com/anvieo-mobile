import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../core/api/api_models.dart';
import '../../core/config/flavor_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/custom_text_field.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/routes/app_routes.dart';
import '../../core/auth/auth_service.dart';
import '../../core/storage/tenant_storage.dart';
import 'forgot_password_page.dart';
import 'new_password_page.dart';
import 'login_grid_background.dart';
import 'terms_of_service_sheet.dart';
import 'privacy_policy_sheet.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  Uint8List? _tenantLogoBytes;
  String? _tenantName;

  @override
  void initState() {
    super.initState();
    _loadTenantData();
  }

  Future<void> _loadTenantData() async {
    final logoBase64 = await TenantStorage.getTenantLogo();
    final tenantName = await TenantStorage.getTenantName();

    if (mounted) {
      Uint8List? bytes;
      if (logoBase64 != null && logoBase64.isNotEmpty) {
        try {
          String cleanBase64 = logoBase64;
          if (cleanBase64.contains(',')) {
            cleanBase64 = cleanBase64.split(',').last;
          }
          cleanBase64 = cleanBase64.replaceAll(RegExp(r'\s+'), '');
          bytes = base64Decode(cleanBase64);
        } catch (_) {
          bytes = null;
        }
      }

      setState(() {
        _tenantLogoBytes = bytes;
        _tenantName = tenantName;
      });
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    // Tutup keyboard: floating SnackBar di atas keyboard inset bisa
    // "off screen" (layout exception) bila keyboard masih terbuka.
    FocusScope.of(context).unfocus();

    await _doLogin();
  }

  Future<void> _doLogin({bool forceTakeover = false}) async {
    setState(() => _isLoading = true);

    final response = await authService.login(
      _usernameController.text.trim(),
      _passwordController.text,
      forceTakeover: forceTakeover,
    );

    if (!mounted) return;

    setState(() => _isLoading = false);

    final session = response.data;
    if (response.success && session != null && session.mustChangePassword) {
      final temporaryPassword = _passwordController.text;
      _passwordController.clear();
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NewPasswordPage(
            username: _usernameController.text.trim(),
            temporaryPassword: temporaryPassword,
            accessToken: session.token?.accessToken ?? '',
          ),
        ),
      );
    } else if (response.success) {
      Navigator.pushReplacementNamed(context, AppRoutes.main, arguments: {'fromLogin': true});
      return;
    }

    // Akun masih terikat ke perangkat lain: tawarkan ambil alih.
    if (response.code == 409 && response.reason == 'bound_other_device') {
      final confirmed = await _showTakeoverDialog(response.boundDevice);
      if (confirmed == true && mounted) {
        await _doLogin(forceTakeover: true);
      }
      return;
    }

    _showErrorSnackBar(response.message);
  }

  Future<bool?> _showTakeoverDialog(BoundDeviceInfo? device) {
    final timeText = _formatAccessTime(device?.lastSeenAt);
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.phonelink_lock_rounded, color: AppColors.accent, size: 32),
        title: const Text(
          'Akun Dipakai di Perangkat Lain',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Akun ini sedang digunakan di perangkat lain. Satu akun hanya bisa aktif di satu perangkat.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            if (device != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    _takeoverRow(Icons.smartphone_rounded, 'Perangkat', device.deviceLabel),
                    if (timeText != null) ...[
                      const SizedBox(height: 8),
                      _takeoverRow(Icons.schedule_rounded, 'Terakhir akses', timeText),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            const Text(
              'Jika Anda lanjut, perangkat lain akan otomatis keluar.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Gunakan di Sini'),
          ),
        ],
      ),
    );
  }

  Widget _takeoverRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textHint, fontWeight: FontWeight.w500)),
              const SizedBox(height: 1),
              Text(value, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    );
  }

  String? _formatAccessTime(String? iso) {
    if (iso == null || iso.trim().isEmpty) return null;
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return null;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}-${two(dt.month)}-${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12)),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Widget _buildLogo() {
    if (_tenantLogoBytes != null) {
      return Image.memory(
        _tenantLogoBytes!,
        width: 140,
        height: 140,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          return Image.asset(
            FlavorConfig.logoAsset,
            width: 140,
            height: 140,
            fit: BoxFit.contain,
          );
        },
      );
    }

    return Image.asset(
      FlavorConfig.logoAsset,
      width: 140,
      height: 140,
      fit: BoxFit.contain,
    );
  }

  // ──────────────────────────────────────────────────────────
  //  Bottom Sheet: Tenant Info + Device Info
  // ──────────────────────────────────────────────────────────

  Future<void> _showInfoSheet() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _InfoSheetContent(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasTenant = _tenantName != null && _tenantName!.isNotEmpty;
    final legalLinkStyle = TextButton.styleFrom(
      foregroundColor: AppColors.accent,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );

    return Scaffold(
      body: LoginGridBackground(
        child: SafeArea(
          child: Stack(
            children: [
              // ── Main Form Content ──
              LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight),
                      child: IntrinsicHeight(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            children: [
                              const Spacer(flex: 2),
                              _buildLogo(),
                              const SizedBox(height: 8),
                              Text(
                                'Employee Self-Service',
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: AppColors.textHint,
                                      letterSpacing: 0.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                              const SizedBox(height: 28),
                              CustomTextField(
                                controller: _usernameController,
                                hint: FlavorConfig.loginHint,
                                prefixIcon: Icons.person_outline,
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return FlavorConfig.loginEmptyError;
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 12),
                              CustomTextField(
                                controller: _passwordController,
                                hint: 'Password',
                                prefixIcon: Icons.lock_outline,
                                obscureText: _obscurePassword,
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    color: AppColors.textHint,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    setState(() => _obscurePassword = !_obscurePassword);
                                  },
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Password tidak boleh kosong';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () {
                                    Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordPage()));
                                  },
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    'Lupa Password?',
                                    style: TextStyle(
                                      color: AppColors.accent,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              CustomButton(
                                text: 'Masuk',
                                isLoading: _isLoading,
                                onPressed: _handleLogin,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 4,
                                children: [
                                  Text(
                                    'Belum punya akun?',
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.pushNamed(context, AppRoutes.activation);
                                    },
                                    child: const Text(
                                      'Aktivasi Akun',
                                      style: TextStyle(
                                        color: AppColors.accent,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(flex: 1),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Column(
                                  children: [
                                    Text(
                                      'Dengan masuk, Anda menyetujui ketentuan penggunaan.',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context).textTheme.bodySmall
                                          ?.copyWith(color: AppColors.textSecondary),
                                    ),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      children: [
                                        TextButton(
                                          style: legalLinkStyle,
                                          onPressed: () =>
                                              TermsOfServiceSheet.show(context),
                                          child: const Text(TermsOfServiceSheet.title),
                                        ),
                                        TextButton(
                                          style: legalLinkStyle,
                                          onPressed: () =>
                                              PrivacyPolicySheet.show(context),
                                          child: const Text(PrivacyPolicySheet.title),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

              // ── Top-left Tenant Badge ──
              if (hasTenant)
                Positioned(
                  top: 12,
                  left: 16,
                  child: GestureDetector(
                    onTap: _showInfoSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.business_rounded, size: 13, color: AppColors.accent),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Text(
                              _tenantName!,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 3),
                          const Icon(Icons.info_outline_rounded, size: 12, color: AppColors.textHint),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
//  Stateful Bottom Sheet Content (loads device info async)
// ════════════════════════════════════════════════════════════

class _InfoSheetContent extends StatefulWidget {
  const _InfoSheetContent();

  @override
  State<_InfoSheetContent> createState() => _InfoSheetContentState();
}

class _InfoSheetContentState extends State<_InfoSheetContent> {
  static const _channel = MethodChannel('com.anvieo/device_info');

  Map<String, String?> _tenantInfo = {};
  List<_InfoItem> _deviceItems = [];
  List<_InfoItem> _networkItems = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAllInfo();
  }

  Future<void> _loadAllInfo() async {
    final tenant = await TenantStorage.getTenantInfo();
    final device = await _gatherDeviceInfo();
    final network = await _gatherNetworkInfo();

    if (mounted) {
      setState(() {
        _tenantInfo = tenant;
        _deviceItems = device;
        _networkItems = network;
        _loading = false;
      });
    }
  }

  Future<List<_InfoItem>> _gatherDeviceInfo() async {
    final items = <_InfoItem>[];

    // Package info
    try {
      final pkg = await PackageInfo.fromPlatform();
      items.add(_InfoItem(Icons.apps_rounded, 'Nama Aplikasi', pkg.appName));
      items.add(_InfoItem(Icons.system_update_alt_rounded, 'Versi Aplikasi', '${pkg.version} (${pkg.buildNumber})'));
    } catch (_) {}

    // Platform device info
    final deviceInfoPlugin = DeviceInfoPlugin();
    try {
      if (Platform.isAndroid) {
        final a = await deviceInfoPlugin.androidInfo;
        items.add(_InfoItem(Icons.phone_android_rounded, 'Brand', a.brand));
        items.add(_InfoItem(Icons.smartphone_rounded, 'Model', a.model));
        items.add(_InfoItem(Icons.factory_rounded, 'Manufacturer', a.manufacturer));
        items.add(_InfoItem(Icons.devices_other_rounded, 'Device', a.device));
        items.add(_InfoItem(Icons.android_rounded, 'Android Version', a.version.release));
        items.add(_InfoItem(Icons.developer_board_rounded, 'SDK Level', a.version.sdkInt.toString()));
        items.add(_InfoItem(Icons.security_rounded, 'Security Patch', a.version.securityPatch ?? '-'));
        items.add(_InfoItem(Icons.memory_rounded, 'Hardware', a.hardware));
        items.add(_InfoItem(Icons.monitor_rounded, 'Display', a.display));
        items.add(_InfoItem(Icons.devices_rounded, 'Perangkat Fisik', a.isPhysicalDevice ? 'Ya' : 'Tidak (Emulator)'));
      } else if (Platform.isIOS) {
        final ios = await deviceInfoPlugin.iosInfo;
        items.add(_InfoItem(Icons.phone_iphone_rounded, 'Nama Device', ios.name));
        items.add(_InfoItem(Icons.smartphone_rounded, 'Model', ios.model));
        items.add(_InfoItem(Icons.apple_rounded, 'System', ios.systemName));
        items.add(_InfoItem(Icons.system_update_alt_rounded, 'System Version', ios.systemVersion));
        items.add(_InfoItem(Icons.memory_rounded, 'Machine', ios.utsname.machine));
        items.add(_InfoItem(Icons.devices_rounded, 'Perangkat Fisik', ios.isPhysicalDevice ? 'Ya' : 'Tidak (Simulator)'));
      }
    } catch (_) {}

    // OS
    items.add(_InfoItem(Icons.computer_rounded, 'Platform', Platform.operatingSystem));
    items.add(_InfoItem(Icons.info_outline_rounded, 'OS Version', Platform.operatingSystemVersion));
    items.add(_InfoItem(Icons.language_rounded, 'Locale', Platform.localeName));

    return items;
  }

  Future<List<_InfoItem>> _gatherNetworkInfo() async {
    final items = <_InfoItem>[];

    // Use native MethodChannel for accurate network info
    try {
      final result = await _channel.invokeMethod<Map>('getNetworkInfo');
      if (result != null) {
        final connType = result['connection_type']?.toString() ?? 'Tidak Diketahui';
        items.add(_InfoItem(Icons.signal_cellular_alt_rounded, 'Tipe Koneksi', connType));

        // ── Nama Koneksi ──
        String connName = '-';
        IconData connNameIcon = Icons.wifi_tethering_rounded;

        if (connType == 'WiFi') {
          connNameIcon = Icons.wifi_rounded;
          String? ssid = result['wifi_ssid']?.toString();
          if (ssid == null || ssid.isEmpty || ssid == '<unknown ssid>') {
            try {
              ssid = await NetworkInfo().getWifiName();
              if (ssid != null) ssid = ssid.replaceAll('"', '');
            } catch (_) {}
          }
          connName = (ssid != null && ssid.isNotEmpty && ssid != '<unknown ssid>')
              ? ssid
              : 'WiFi Terhubung';
        } else if (connType == 'Mobile Data') {
          connNameIcon = Icons.sim_card_rounded;
          final carrier = result['carrier_name']?.toString();
          final simOp = result['sim_operator']?.toString();
          if (carrier != null && carrier.isNotEmpty && carrier != 'Tidak Diketahui' && carrier != 'Memerlukan Izin') {
            connName = carrier;
          } else if (simOp != null && simOp.isNotEmpty && simOp != '-') {
            connName = simOp;
          } else {
            connName = 'Data Seluler';
          }
        } else if (connType == 'Ethernet') {
          connNameIcon = Icons.settings_ethernet_rounded;
          connName = 'Koneksi Ethernet (LAN)';
        } else if (connType == 'VPN') {
          connNameIcon = Icons.vpn_lock_rounded;
          connName = 'Virtual Private Network';
        } else {
          connName = 'Tidak Terkoneksi';
        }

        items.add(_InfoItem(connNameIcon, 'Nama Koneksi', connName));

        if (connType == 'WiFi') {
          final bssid = result['wifi_bssid']?.toString();
          if (bssid != null && bssid.isNotEmpty) {
            items.add(_InfoItem(Icons.router_rounded, 'WiFi BSSID', bssid));
          }
          final rssi = result['wifi_rssi'];
          if (rssi != null) {
            items.add(_InfoItem(Icons.signal_wifi_4_bar_rounded, 'Kekuatan Sinyal (RSSI)', '$rssi dBm'));
          }
          final signalLabel = result['wifi_signal_label']?.toString();
          if (signalLabel != null) {
            items.add(_InfoItem(_signalIcon(result['wifi_signal_level']), 'Status Sinyal', signalLabel));
          }
          final linkSpeed = result['wifi_link_speed'];
          if (linkSpeed != null) {
            items.add(_InfoItem(Icons.speed_rounded, 'Link Speed', '$linkSpeed Mbps'));
          }
          final freq = result['wifi_frequency'];
          if (freq != null) {
            final band = (freq as int) > 3000 ? '5 GHz' : '2.4 GHz';
            items.add(_InfoItem(Icons.cell_tower_rounded, 'Frekuensi', '$freq MHz ($band)'));
          }
        }

        if (connType == 'Mobile Data') {
          final simOp = result['sim_operator']?.toString();
          if (simOp != null && simOp.isNotEmpty && simOp != '-') {
            items.add(_InfoItem(Icons.sim_card_outlined, 'SIM Operator', simOp));
          }
          final netType = result['network_type_name']?.toString();
          if (netType != null) {
            items.add(_InfoItem(Icons.cell_tower_rounded, 'Tipe Jaringan', netType));
          }
        }

        // Bandwidth
        final down = result['downstream_bandwidth'];
        if (down != null && (down as int) > 0) {
          final downMbps = (down / 1000).toStringAsFixed(1);
          items.add(_InfoItem(Icons.download_rounded, 'Bandwidth Download', '$downMbps Mbps'));
        }
        final up = result['upstream_bandwidth'];
        if (up != null && (up as int) > 0) {
          final upMbps = (up / 1000).toStringAsFixed(1);
          items.add(_InfoItem(Icons.upload_rounded, 'Bandwidth Upload', '$upMbps Mbps'));
        }
      }
    } catch (_) {
      // Fallback: use connectivity_plus
      try {
        final connectivity = await Connectivity().checkConnectivity();
        final isWifi = connectivity.contains(ConnectivityResult.wifi);
        final isMobile = connectivity.contains(ConnectivityResult.mobile);

        final connType = isWifi
            ? 'WiFi'
            : (isMobile
                ? 'Mobile Data'
                : (connectivity.contains(ConnectivityResult.ethernet) ? 'Ethernet' : 'Tidak Ada Koneksi'));
        items.add(_InfoItem(Icons.signal_cellular_alt_rounded, 'Tipe Koneksi', connType));

        String connName = '-';
        if (isWifi) {
          try {
            final name = await NetworkInfo().getWifiName();
            connName = (name != null && name.isNotEmpty) ? name.replaceAll('"', '') : 'WiFi Terhubung';
          } catch (_) {
            connName = 'WiFi Terhubung';
          }
        } else if (isMobile) {
          connName = 'Data Seluler';
        }
        items.add(_InfoItem(isWifi ? Icons.wifi_rounded : Icons.sim_card_rounded, 'Nama Koneksi', connName));
      } catch (_) {
        items.add(_InfoItem(Icons.signal_wifi_off_rounded, 'Tipe Koneksi', 'Gagal mendeteksi'));
      }
    }

    // WiFi IP via network_info_plus (fallback/additional)
    try {
      final networkInfo = NetworkInfo();
      final wifiIP = await networkInfo.getWifiIP();
      if (wifiIP != null && wifiIP.isNotEmpty) {
        items.add(_InfoItem(Icons.dns_rounded, 'IP Address', wifiIP));
      }
    } catch (_) {}

    return items;
  }

  IconData _signalIcon(dynamic level) {
    if (level == null) return Icons.signal_wifi_4_bar_rounded;
    final l = level as int;
    if (l <= 0) return Icons.signal_wifi_0_bar_rounded;
    if (l == 1) return Icons.network_wifi_1_bar_rounded;
    if (l == 2) return Icons.network_wifi_2_bar_rounded;
    if (l == 3) return Icons.network_wifi_3_bar_rounded;
    return Icons.signal_wifi_4_bar_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Title
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 20, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Informasi Aplikasi',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.close, size: 20, color: AppColors.textHint),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Content
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                    : ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        children: [
                          // ── Tenant Section ──
                          if (_tenantInfo['name'] != null) ...[
                            _sectionHeader('Informasi Tenant'),
                            const SizedBox(height: 10),
                            _infoCard([
                              if (_tenantInfo['name'] != null)
                                _InfoItem(Icons.business_rounded, 'Nama', _tenantInfo['name']!),
                              if (_tenantInfo['legal_name'] != null)
                                _InfoItem(Icons.verified_outlined, 'Nama Legal', _tenantInfo['legal_name']!),
                              if (_tenantInfo['address'] != null)
                                _InfoItem(Icons.location_on_outlined, 'Alamat', _tenantInfo['address']!),
                              if (_tenantInfo['phone'] != null)
                                _InfoItem(Icons.phone_outlined, 'Telepon', _tenantInfo['phone']!),
                              if (_tenantInfo['email'] != null)
                                _InfoItem(Icons.email_outlined, 'Email', _tenantInfo['email']!),
                              if (_tenantInfo['website'] != null)
                                _InfoItem(Icons.language_rounded, 'Website', _tenantInfo['website']!),
                            ]),
                            const SizedBox(height: 20),
                          ],

                          // ── Network Section ──
                          _sectionHeader('Informasi Jaringan'),
                          const SizedBox(height: 10),
                          _infoCard(_networkItems),
                          const SizedBox(height: 20),

                          // ── Device Section ──
                          _sectionHeader('Informasi Perangkat'),
                          const SizedBox(height: 10),
                          _infoCard(_deviceItems),
                          const SizedBox(height: 24),

                          // ── Hapus Local Storage Button ──
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.delete_sweep_outlined, color: AppColors.error, size: 18),
                              label: const Text(
                                'Hapus Data Local Storage',
                                style: TextStyle(
                                  color: AppColors.error,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                side: const BorderSide(color: AppColors.error),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                backgroundColor: AppColors.error.withValues(alpha: 0.05),
                              ),
                              onPressed: _handleClearLocalStorage,
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleClearLocalStorage() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 32),
        title: const Text(
          'Hapus Local Storage?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Semua data konfigurasi tenant dan cache lokal di aplikasi ini akan dihapus. Aplikasi akan langsung dimuat ulang dari awal.',
          style: TextStyle(fontSize: 13, height: 1.4),
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus & Reload'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await TenantStorage.clearTenantInfo();

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      Navigator.pushNamedAndRemoveUntil(context, AppRoutes.splash, (route) => false);
    }
  }

  Widget _sectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary,
        letterSpacing: 0.3,
      ),
    );
  }

  Widget _infoCard(List<_InfoItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (context, index) => const Divider(height: 1, indent: 42),
        itemBuilder: (context, index) {
          final item = items[index];
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(item.icon, size: 16, color: AppColors.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.label,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textHint,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.value,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _InfoItem {
  final IconData icon;
  final String label;
  final String value;

  _InfoItem(this.icon, this.label, this.value);
}

