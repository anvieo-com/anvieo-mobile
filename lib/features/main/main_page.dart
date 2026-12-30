import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../core/services/branch_service.dart';
import '../home/home_page.dart';
import '../dashboard/dashboard_page.dart';
import '../absen/absen_page.dart';
import '../profil/profil_page.dart';
import '../home/widgets/garda_ai_sphere.dart';
import '../ai_chat/widgets/garda_ai_chat_sheet.dart';
import '../ai_chat/controllers/garda_ai_controller.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  /// Menu baru disusun setelah fitur role terbaca, supaya tab yang ditutup tidak sempat tampil.
  bool _ready = false;

  static const _garda = 'garda';

  /// Tab yang terbuka bagi role ini; urutannya sama dengan bilah bawah.
  List<(String, Widget)> get _tabs {
    final access = branchService.access.value;
    return [
      ('home', const HomePage()),
      if (access.can(AppFeature.kpi)) ('kpi', const DashboardPage()),
      (_garda, const SizedBox.shrink()), // membuka lembar Garda AI, bukan halaman
      if (access.can(AppFeature.attendance)) ('riwayat', const AbsenPage()),
      ('profil', const ProfilPage()),
    ];
  }

  String _current = 'home';

  @override
  void initState() {
    super.initState();
    gardaAiController.addListener(_onGardaUpdate);
    branchService.access.addListener(_onAccessChanged);
    branchService.load().then((_) {}, onError: (_) {}).whenComplete(() {
      if (mounted) setState(() => _ready = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null && args['fromLogin'] == true) {
        _showLoginSuccessToast();
      }
    });
  }

  @override
  void dispose() {
    gardaAiController.removeListener(_onGardaUpdate);
    branchService.access.removeListener(_onAccessChanged);
    super.dispose();
  }

  void _onGardaUpdate() {
    if (mounted) setState(() {});
  }

  void _onAccessChanged() {
    if (mounted && _ready) setState(() {});
  }

  void _showLoginSuccessToast() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Selamat datang kembali!',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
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
    if (!_ready) return const Scaffold();
    final tabs = _tabs;
    // Tab yang sedang dibuka bisa hilang bila fiturnya baru ditutup: kembali ke Home.
    final found = tabs.indexWhere((tab) => tab.$1 == _current);
    final index = found < 0 ? 0 : found;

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
            body: IndexedStack(
              index: index,
              children: [for (final (name, page) in tabs) KeyedSubtree(key: ValueKey(name), child: page)],
            ),
            bottomNavigationBar: BottomNavigationBar(
              currentIndex: index,
              type: BottomNavigationBarType.fixed,
              selectedFontSize: 11,
              unselectedFontSize: 11,
              onTap: (i) {
                if (tabs[i].$1 == _garda) {
                  gardaAiController.openChat();
                } else {
                  setState(() => _current = tabs[i].$1);
                }
              },
              items: [for (final (name, _) in tabs) _navItem(name)],
            ),
          ),
          const GardaAiChatSheet(),
        ],
      ),
    );
  }

  BottomNavigationBarItem _navItem(String name) {
    if (name == _garda) {
      final sphere = Transform.translate(
        offset: const Offset(0, -2),
        child: GardaAiSphere(size: 38, onTap: () => gardaAiController.openChat()),
      );
      return BottomNavigationBarItem(icon: sphere, activeIcon: sphere, label: '');
    }
    final (icon, activeIcon, label) = switch (name) {
      'kpi' => (Icons.analytics_outlined, Icons.analytics_rounded, 'My KPI'),
      'riwayat' => (Icons.history_rounded, Icons.history_rounded, 'Riwayat'),
      'profil' => (Icons.person_outline_rounded, Icons.person_rounded, 'Profil'),
      _ => (Icons.home_outlined, Icons.home_rounded, 'Home'),
    };
    return BottomNavigationBarItem(icon: Icon(icon), activeIcon: Icon(activeIcon), label: label);
  }
}
