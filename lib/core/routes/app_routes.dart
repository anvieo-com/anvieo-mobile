import 'package:material_ui/material_ui.dart';
import '../../features/splash/splash_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/activation/activation_page.dart';
import '../../features/main/main_page.dart';
import '../../features/absen/absen_page.dart';

/// Observer navigasi global. Dipakai halaman (mis. Home) untuk mendeteksi
/// ketika route di atasnya ditutup (didPopNext) sehingga data bisa di-refresh.
final RouteObserver<ModalRoute<void>> appRouteObserver = RouteObserver<ModalRoute<void>>();

class AppRoutes {
  static const String splash = '/';
  static const String login = '/login';
  static const String activation = '/activation';
  static const String main = '/main';
  static const String riwayatAbsensi = '/riwayat-absensi';

  static Map<String, WidgetBuilder> get routes => {
        splash: (context) => const SplashPage(),
        login: (context) => const LoginPage(),
        activation: (context) => const ActivationPage(),
        main: (context) => const MainPage(),
        riwayatAbsensi: (context) => const AbsenPage(),
      };
}
