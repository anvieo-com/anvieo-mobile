import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../home/home_page.dart';
import '../dashboard/dashboard_page.dart';
import '../absen/absen_page.dart';
import '../profil/profil_page.dart';
import '../ai_chat/widgets/garda_ai_chat_sheet.dart';
import '../ai_chat/controllers/garda_ai_controller.dart';
import '../../core/services/session_socket_service.dart';
import 'widgets/main_nav_bar.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> with WidgetsBindingObserver {
  int _currentIndex = 0;

  final List<Widget> _pages = const [
    HomePage(),
    DashboardPage(),
    SizedBox.shrink(), // Index 2 placeholder (Garda AI opens bottom sheet overlay)
    AbsenPage(),
    ProfilPage(),
  ];

  @override
  void initState() {
    super.initState();
    gardaAiController.addListener(_onGardaUpdate);
    // Jaga koneksi notifikasi sesi: memberi tahu & mengeluarkan perangkat ini
    // secara real-time bila akun diambil alih di perangkat lain.
    WidgetsBinding.instance.addObserver(this);
    SessionSocketService.instance.start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null && args['fromLogin'] == true) {
        _showLoginSuccessToast(
          args['activated'] == true
              ? 'Akun Anda sudah aktif. Selamat datang!'
              : 'Selamat datang kembali!',
        );
      }
    });
  }

  @override
  void dispose() {
    gardaAiController.removeListener(_onGardaUpdate);
    WidgetsBinding.instance.removeObserver(this);
    SessionSocketService.instance.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kembali ke foreground: sambungkan ulang bila koneksi sempat terputus.
    if (state == AppLifecycleState.resumed) {
      SessionSocketService.instance.start();
    }
  }

  void _onGardaUpdate() {
    if (mounted) setState(() {});
  }

  void _showLoginSuccessToast(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF16A34A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _showExitConfirmation() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.exit_to_app_rounded, color: Color(0xFFEF4444), size: 22),
            SizedBox(width: 8),
            Text('Keluar Aplikasi?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari aplikasi Anvieo ESS?',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Ya, Keluar'),
          ),
        ],
      ),
    );

    if (shouldExit == true) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    int activePageIndex = _currentIndex == 2 ? 0 : _currentIndex;
    if (_pages.isEmpty) {
      activePageIndex = 0;
    } else if (activePageIndex < 0 || activePageIndex >= _pages.length) {
      activePageIndex = 0;
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (gardaAiController.isOpen) {
          gardaAiController.closeChat();
        } else {
          _showExitConfirmation();
        }
      },
      child: Stack(
        children: [
          Scaffold(
            body: IndexedStack(index: activePageIndex, children: _pages),
            bottomNavigationBar: MainNavBar(
              currentIndex: activePageIndex,
              onSelect: (i) => setState(() => _currentIndex = i),
              onOpenAi: gardaAiController.openChat,
            ),
          ),
          const GardaAiChatSheet(),
        ],
      ),
    );
  }
}
