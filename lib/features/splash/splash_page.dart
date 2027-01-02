import 'dart:convert';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../../core/config/flavor_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/routes/app_routes.dart';
import '../../core/auth/auth_service.dart';
import '../../core/storage/tenant_storage.dart';
import '../../core/services/startup_requirements_service.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with WidgetsBindingObserver {
  Uint8List? _tenantLogoBytes;

  /// null = masih tahap branding/pengecekan awal.
  List<RequirementItem>? _items;
  bool _rechecking = false;
  bool _proceeding = false;
  RequirementKey? _resolvingKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pengguna mungkin kembali dari Pengaturan sistem setelah mengaktifkan
    // GPS / izin: periksa ulang secara otomatis.
    if (state == AppLifecycleState.resumed &&
        _items != null &&
        !_proceeding &&
        mounted) {
      _evaluate();
    }
  }

  Future<void> _start() async {
    // Muat logo tenant bila ada (tetap seperti sebelumnya).
    final logoBase64 = await TenantStorage.getTenantLogo();
    if (logoBase64 != null && logoBase64.isNotEmpty) {
      try {
        String clean = logoBase64;
        if (clean.contains(',')) clean = clean.split(',').last;
        clean = clean.replaceAll(RegExp(r'\s+'), '');
        _tenantLogoBytes = base64Decode(clean);
      } catch (_) {}
    }
    if (mounted) setState(() {});

    // Jeda minimum animasi splash.
    await Future.delayed(const Duration(milliseconds: 600));
    await _evaluate();
  }

  /// Periksa prasyarat. Bila semua yang wajib terpenuhi → lanjut; bila belum,
  /// tampilkan daftar yang harus dibereskan.
  Future<void> _evaluate() async {
    if (_proceeding) return;
    final items = await startupRequirementsService.evaluate();
    if (!mounted) return;

    if (startupRequirementsService.allMandatorySatisfied(items)) {
      setState(() => _items = items);
      await _proceed();
    } else {
      setState(() {
        _items = items;
        _rechecking = false;
      });
    }
  }

  Future<void> _proceed() async {
    if (_proceeding) return;
    _proceeding = true;
    final isAuth = await authService.checkAuthOnStartup();
    if (!mounted) return;
    Navigator.pushReplacementNamed(
      context,
      isAuth ? AppRoutes.main : AppRoutes.login,
    );
  }

  Future<void> _recheck() async {
    if (_rechecking || _proceeding) return;
    setState(() => _rechecking = true);
    await _evaluate();
  }

  Future<void> _resolve(RequirementItem item) async {
    if (_resolvingKey != null || _proceeding) return;
    setState(() => _resolvingKey = item.key);
    try {
      await startupRequirementsService.resolve(item);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _resolvingKey = null);
    // Periksa ulang setelah aksi (dialog izin in-app langsung terbarui; untuk
    // yang membuka Pengaturan, lifecycle resumed akan memicu cek ulang juga).
    await _evaluate();
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final needsChecklist = _items != null &&
        !startupRequirementsService.allMandatorySatisfied(_items!);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: needsChecklist ? _buildChecklist() : _buildBranding(),
      ),
    );
  }

  Widget _buildBranding() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _logo(120),
          const SizedBox(height: 16),
          const Text(
            'Employee Self-Service',
            style: TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 36),
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _logo(double size) {
    if (_tenantLogoBytes != null) {
      return Image.memory(
        _tenantLogoBytes!,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (c, e, s) => Image.asset(
          FlavorConfig.logoAsset,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      );
    }
    return Image.asset(
      FlavorConfig.logoAsset,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  Widget _buildChecklist() {
    final items = _items ?? const <RequirementItem>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 18),
      child: Column(
        children: [
          const SizedBox(height: 8),
          _logo(54),
          const SizedBox(height: 14),
          const Text(
            'Persiapan Aplikasi',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Lengkapi hal berikut agar aplikasi siap dipakai untuk absensi.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i != 0)
                    const Divider(
                        height: 1, thickness: 1, color: AppColors.divider),
                  _buildRow(items[i]),
                ],
              ],
            ),
          ),
          _buildBottom(),
        ],
      ),
    );
  }

  Widget _buildRow(RequirementItem item) {
    final bool resolving = _resolvingKey == item.key;
    final Color tone = item.satisfied
        ? AppColors.success
        : (item.mandatory ? AppColors.error : AppColors.warning);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Icon(_iconFor(item.key), color: tone, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (!item.mandatory)
                      const Text(
                        '  · opsional',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textHint,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _trailing(item, resolving),
        ],
      ),
    );
  }

  Widget _trailing(RequirementItem item, bool resolving) {
    if (item.satisfied) {
      return const Icon(
        Icons.check_circle_rounded,
        color: AppColors.success,
        size: 27,
      );
    }
    if (resolving) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
      );
    }
    final bool filled = item.mandatory;
    return TextButton(
      onPressed: () => _resolve(item),
      style: TextButton.styleFrom(
        backgroundColor: filled ? AppColors.primary : Colors.transparent,
        foregroundColor: filled ? Colors.white : AppColors.primary,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: filled
              ? BorderSide.none
              : const BorderSide(color: AppColors.border),
        ),
      ),
      child: Text(
        _actionLabel(item),
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildBottom() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Item wajib harus dipenuhi. Setelah lengkap, aplikasi lanjut otomatis ke login.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: AppColors.textHint, height: 1.3),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed: _rechecking ? null : _recheck,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: _rechecking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh_rounded, size: 20),
            label: Text(_rechecking ? 'Memeriksa…' : 'Periksa Ulang'),
          ),
        ),
      ],
    );
  }

  IconData _iconFor(RequirementKey key) {
    switch (key) {
      case RequirementKey.internet:
        return Icons.wifi_rounded;
      case RequirementKey.gps:
        return Icons.my_location_rounded;
      case RequirementKey.location:
        return Icons.location_on_rounded;
      case RequirementKey.camera:
        return Icons.photo_camera_rounded;
      case RequirementKey.notification:
        return Icons.notifications_rounded;
    }
  }

  String _actionLabel(RequirementItem item) {
    if (item.needsSettings) return 'Buka Pengaturan';
    switch (item.key) {
      case RequirementKey.internet:
        return 'Coba Lagi';
      case RequirementKey.gps:
        return 'Aktifkan GPS';
      case RequirementKey.location:
      case RequirementKey.camera:
      case RequirementKey.notification:
        return 'Izinkan';
    }
  }
}
