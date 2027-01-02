import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'core/api/lets_encrypt_root.dart';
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

  runApp(const AnvieoApp());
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
