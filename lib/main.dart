import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'core/api/api_client.dart';
import 'core/api/lets_encrypt_root.dart';
import 'core/auth/auth_service.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'core/routes/app_routes.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  trustLetsEncryptRoot();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  // Inisialisasi notifikasi pengingat absensi (exact alarm lokal).
  await NotificationService.instance.init();
  NotificationService.instance.onNotificationTap = (payload) {
    if (payload != null && payload.startsWith('/')) {
      appNavigatorKey.currentState?.pushNamed(payload);
    }
  };

  ApiClient.instance.onPasswordReset = returnToLoginAfterReset;

  runApp(const AnvieoApp());
}

bool _returningToLogin = false;

/// Password direset HR saat aplikasi masih masuk: semua permintaan ditolak server sampai
/// passwordnya diganti, dan penggantiannya dimulai dari login dengan password sementara.
Future<void> returnToLoginAfterReset() async {
  final navigator = appNavigatorKey.currentState;
  if (_returningToLogin || navigator == null) return;
  _returningToLogin = true;
  try {
    await authService.logout();
    if (!navigator.mounted) return;
    navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
    await showDialog<void>(
      context: navigator.context,
      builder: (context) => AlertDialog(
        title: const Text('Password Anda direset HR'),
        content: const Text('Masuk lagi dengan password sementara dari HR, lalu buat password baru.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Mengerti')),
        ],
      ),
    );
  } finally {
    _returningToLogin = false;
  }
}

class AnvieoApp extends StatelessWidget {
  const AnvieoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Anvieo ESS',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      navigatorObservers: [appRouteObserver],
      theme: AppTheme.lightTheme,
      initialRoute: AppRoutes.splash,
      routes: AppRoutes.routes,
    );
  }
}
