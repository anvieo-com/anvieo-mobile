import 'package:material_ui/material_ui.dart';
import '../../core/services/branch_service.dart';
import '../../core/theme/app_colors.dart';
import '../approval/approval_page.dart';
import '../absen/absen_page.dart';
import '../absen/pages/titik_absen_page.dart';
import '../dashboard/dashboard_page.dart';
import '../pengajuan/ijin_list_page.dart';
import '../pengajuan/cuti_list_page.dart';

class AllMenusPage extends StatefulWidget {
  const AllMenusPage({super.key});

  @override
  State<AllMenusPage> createState() => _AllMenusPageState();
}

class _AllMenusPageState extends State<AllMenusPage> {
  int _selectedFilter = 0;
  final _searchController = TextEditingController();

  static const _filters = ['Semua', 'Kehadiran', 'Perijinan', 'Kinerja'];

  static const _allMenus = [
    {'icon': Icons.fingerprint_rounded, 'label': 'Absen', 'feature': AppFeature.attendance, 'bg': Color(0xFFDBEAFE), 'filter': 1},
    {'icon': Icons.place_rounded, 'label': 'Titik Absen', 'feature': AppFeature.attendance, 'bg': Color(0xFFEDE9FE), 'filter': 1},
    {'icon': Icons.assignment_rounded, 'label': 'Ijin', 'feature': AppFeature.permit, 'bg': Color(0xFFDBEAFE), 'filter': 2},
    {'icon': Icons.card_travel_rounded, 'label': 'Dinas', 'feature': AppFeature.permit, 'bg': Color(0xFFE0E7FF), 'filter': 2},
    {'icon': Icons.event_busy_rounded, 'label': 'Cuti', 'feature': AppFeature.leave, 'bg': Color(0xFFFEF3C7), 'filter': 2},
    {'icon': Icons.fact_check_rounded, 'label': 'Persetujuan', 'feature': AppFeature.approval, 'bg': Color(0xFFFFE4E6), 'filter': 2},
    {'icon': Icons.insights_rounded, 'label': 'My KPI', 'feature': AppFeature.kpi, 'bg': Color(0xFFD1FAE5), 'filter': 3},
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _handleMenuTap(String label) {
    if (label == 'Absen') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const AbsenPage()));
    } else if (label == 'Titik Absen') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TitikAbsenPage()));
    } else if (label == 'Ijin') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const IjinListPage()));
    } else if (label == 'Dinas') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const IjinListPage(
            title: 'Daftar Dinas',
            permissionType: 'dinas',
            excludeTypes: [],
            formType: 'Dinas',
          ),
        ),
      );
    } else if (label == 'Cuti') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CutiListPage()));
    } else if (label == 'Persetujuan') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ApprovalPage()));
    } else if (label == 'My KPI') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const DashboardPage()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.toLowerCase();
    final access = branchService.access.value;
    var filtered = _allMenus
        .where((m) => access.can(m['feature'] as String) && (_selectedFilter == 0 || m['filter'] == _selectedFilter))
        .toList();
    if (query.isNotEmpty) {
      filtered = filtered.where((m) => (m['label'] as String).toLowerCase().contains(query)).toList();
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Semua Menu'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                hintText: 'Cari menu...',
                hintStyle: const TextStyle(fontSize: 12),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: query.isNotEmpty
                    ? GestureDetector(
                        onTap: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        child: const Icon(Icons.close_rounded, size: 16),
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
                filled: true,
                fillColor: AppColors.surface,
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: _filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final selected = _selectedFilter == i;
                return GestureDetector(
                  onTap: () => setState(() => _selectedFilter = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: selected ? AppColors.primary : AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: selected ? AppColors.primary : AppColors.border),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _filters[i],
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: selected ? Colors.white : AppColors.textSecondary),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('Menu tidak ditemukan', style: TextStyle(fontSize: 12, color: AppColors.textHint)))
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.85,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final m = filtered[index];
                      return GestureDetector(
                        onTap: () => _handleMenuTap(m['label'] as String),
                        child: _menuGridItem(
                          icon: m['icon'] as IconData,
                          label: m['label'] as String,
                          bg: m['bg'] as Color,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _menuGridItem({required IconData icon, required String label, required Color bg}) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: AppColors.primary, size: 20),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textPrimary), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
