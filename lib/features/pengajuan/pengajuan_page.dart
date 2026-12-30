import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/pengajuan_service.dart';
import 'models/pengajuan_models.dart';
import 'cuti_list_page.dart';
import 'pengajuan_form_page.dart';

class PengajuanPage extends StatefulWidget {
  const PengajuanPage({super.key});

  @override
  State<PengajuanPage> createState() => _PengajuanPageState();
}

class _PengajuanPageState extends State<PengajuanPage> {
  PengajuanSummary? _summary;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() => _isLoading = true);
    final result = await pengajuanService.getSummary();
    if (!mounted) return;

    if (result.success && result.data != null) {
      setState(() {
        _summary = PengajuanSummary.fromJson(result.data as Map<String, dynamic>);
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadSummary,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Dashboard Perijinan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text(
                  _summary != null ? 'Tahun ${_summary!.year}' : 'Memuat...',
                  style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                _buildSummaryGrid(),
                const SizedBox(height: 18),
                _buildCategorySection(),
                const SizedBox(height: 18),
                _buildQuickActions(),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddOptions(context),
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ),
    );
  }

  Widget _buildSummaryGrid() {
    final ijin = _summary?.ijin ?? PengajuanCategorySummary(total: 0, pending: 0, approved: 0);
    final cuti = _summary?.cuti ?? PengajuanCategorySummary(total: 0, pending: 0, approved: 0);

    final items = [
      {'label': 'Total Ijin', 'count': ijin.total, 'icon': Icons.assignment_rounded, 'color': const Color(0xFF3B82F6)},
      {'label': 'Total Cuti', 'count': cuti.total, 'icon': Icons.event_busy_rounded, 'color': const Color(0xFFF59E0B)},
      {'label': 'Menunggu', 'count': ijin.pending + cuti.pending, 'icon': Icons.hourglass_top_rounded, 'color': const Color(0xFFF59E0B)},
      {'label': 'Disetujui', 'count': ijin.approved + cuti.approved, 'icon': Icons.check_circle_rounded, 'color': const Color(0xFF10B981)},
    ];

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.2,
      children: items.map((s) {
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Row(
            children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: (s['color'] as Color).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(s['icon'] as IconData, size: 18, color: s['color'] as Color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(s['label'] as String, style: TextStyle(fontSize: 9, color: AppColors.textSecondary)),
                    const SizedBox(height: 2),
                    Text(
                      _isLoading ? '-' : '${s['count']}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary, height: 1),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCategorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Kategori Pengajuan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        const SizedBox(height: 10),
        _categoryCard(
          icon: Icons.assignment_rounded,
          iconColor: const Color(0xFF3B82F6),
          bgColor: const Color(0xFFDBEAFE),
          title: 'Ijin',
          subtitle: _summary != null ? '${_summary!.ijin.total} pengajuan tahun ini' : 'Pengajuan ijin tidak hadir / dinas',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PengajuanFormPage(type: 'Ijin'))),
        ),
        const SizedBox(height: 8),
        _categoryCard(
          icon: Icons.event_busy_rounded,
          iconColor: const Color(0xFFF59E0B),
          bgColor: const Color(0xFFFEF3C7),
          title: 'Cuti',
          subtitle: _summary != null ? '${_summary!.cuti.total} pengajuan tahun ini' : 'Pengajuan cuti tahunan / khusus',
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CutiListPage())),
        ),
      ],
    );
  }

  Widget _categoryCard({
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(
          children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textHint),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Menu Lainnya', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _quickActionCard(Icons.assignment_rounded, 'Ijin', const Color(0xFF3B82F6), const Color(0xFFDBEAFE))),
            const SizedBox(width: 8),
            Expanded(child: _quickActionCard(Icons.event_busy_rounded, 'Cuti', const Color(0xFFF59E0B), const Color(0xFFFEF3C7))),
            const SizedBox(width: 8),
            Expanded(child: _quickActionHrm(Icons.insights_rounded, 'KPI Saya', const Color(0xFF10B981), const Color(0xFFD1FAE5))),
          ],
        ),
      ],
    );
  }

  Widget _quickActionCard(IconData icon, String label, Color iconColor, Color bgColor) {
    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => label == 'Cuti' ? const CutiListPage() : PengajuanFormPage(type: label)));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 1))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _quickActionHrm(IconData icon, String label, Color iconColor, Color bgColor) {
    return GestureDetector(
      onTap: () {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fitur $label sedang dalam pengembangan'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            duration: const Duration(seconds: 2),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 1))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
          ],
        ),
      ),
    );
  }

  void _showAddOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              const Text('Buat Pengajuan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              _optionItem(context, Icons.assignment_rounded, 'Ijin', const Color(0xFF3B82F6)),
              _optionItem(context, Icons.event_busy_rounded, 'Cuti', const Color(0xFFF59E0B)),
              const Divider(height: 20, indent: 20, endIndent: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('HRM HX & HCM', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textHint, letterSpacing: 0.5)),
                ),
              ),
              _hrmItem(context, Icons.insights_rounded, 'KPI Saya', const Color(0xFF10B981)),
              _hrmItem(context, Icons.receipt_long_rounded, 'Slip Gaji', const Color(0xFFEC4899), soon: true),
              _hrmItem(context, Icons.calendar_month_rounded, 'Kalender Kerja', const Color(0xFF6366F1), soon: true),
              _hrmItem(context, Icons.workspace_premium_rounded, 'Pelatihan & Sertifikasi', const Color(0xFFF97316), soon: true),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Widget _optionItem(BuildContext context, IconData icon, String label, Color color) {
    return ListTile(
      leading: Container(
        width: 36, height: 36,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, color: color, size: 18),
      ),
      title: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textHint),
      onTap: () {
        Navigator.pop(context);
        Navigator.push(context, MaterialPageRoute(builder: (_) => label == 'Cuti' ? const CutiListPage() : PengajuanFormPage(type: label)));
      },
    );
  }

  Widget _hrmItem(BuildContext context, IconData icon, String label, Color color, {bool soon = false}) {
    return ListTile(
      enabled: !soon,
      leading: Container(
        width: 36, height: 36,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, color: color, size: 18),
      ),
      title: Row(
        children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: soon ? AppColors.textHint : AppColors.textPrimary)),
          if (soon) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: AppColors.warning.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
              child: const Text('Segera', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: AppColors.warning)),
            ),
          ],
        ],
      ),
      onTap: soon
          ? null
          : () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Fitur $label sedang dalam pengembangan'),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
    );
  }
}
