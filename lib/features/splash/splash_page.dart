import 'dart:convert';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/routes/app_routes.dart';
import '../../core/auth/auth_service.dart';
import '../../core/storage/tenant_storage.dart';
import '../../core/config/flavor_config.dart';

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  Uint8List? _tenantLogoBytes;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    // Muat logo dari local storage jika ada
    final logoBase64 = await TenantStorage.getTenantLogo();
    if (logoBase64 != null && logoBase64.isNotEmpty) {
      try {
        String clean = logoBase64;
        if (clean.contains(',')) {
          clean = clean.split(',').last;
        }
        clean = clean.replaceAll(RegExp(r'\s+'), '');
        _tenantLogoBytes = base64Decode(clean);
      } catch (_) {}
    }
    if (mounted) setState(() {});

    // Berikan jeda minimum animasi splash
    await Future.delayed(const Duration(milliseconds: 600));

    // Periksa autentikasi startup
    final isAuth = await authService.checkAuthOnStartup();

    if (!mounted) return;

    if (isAuth) {
      Navigator.pushReplacementNamed(context, AppRoutes.main);
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.login);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_tenantLogoBytes != null)
              Image.memory(
                _tenantLogoBytes!,
                width: 140,
                height: 140,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => Image.asset(
                  FlavorConfig.logoAsset,
                  width: 140,
                  height: 140,
                  fit: BoxFit.contain,
                ),
              )
            else
              Image.asset(
                FlavorConfig.logoAsset,
                width: 140,
                height: 140,
                fit: BoxFit.contain,
              ),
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
      ),
    );
  }
}
