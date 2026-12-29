import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/kpi_service.dart';
import '../kpi/models/kpi_models.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  String _selectedPeriod = 'Tahun 2026';
  bool _isLoading = true;
  String? _errorMessage;

  KpiDashboard? _kpi;

  final List<String> _periods = [
    'Tahun 2026',
    'Tahun 2025',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final year = int.tryParse(_selectedPeriod.replaceAll(RegExp(r'[^0-9]'), ''));
    final kpiResult = await kpiService.getPersonalKpi(year: year);

    if (!mounted) return;

    setState(() {
      if (kpiResult.success && kpiResult.data != null) {
        _kpi = kpiResult.data;
      } else {
        _errorMessage = kpiResult.message.isNotEmpty ? kpiResult.message : 'Gagal memuat data KPI';
      }

      _isLoading = false;
    });
  }

  Future<void> _onRefresh() async {
    await _loadData();
  }

  void _showPeriodPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                'Pilih Periode KPI',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ..._periods.map((p) {
                final isSelected = p == _selectedPeriod;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                    color: isSelected ? AppColors.primary : AppColors.textHint,
                    size: 20,
                  ),
                  title: Text(
                    p,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? AppColors.primary : AppColors.textPrimary,
                    ),
                  ),
                  trailing: isSelected
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('Aktif', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.primary)),
                        )
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    if (_selectedPeriod != p) {
                      setState(() => _selectedPeriod = p);
                      _loadData();
                    }
                  },
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _onRefresh,
              color: AppColors.primary,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  _buildHeader(),
                  if (_kpi != null) ...[
                    _buildOverallCard(_kpi!),
                    _buildSummaryGrid(_kpi!),
                    _buildDetailedKpiList(_kpi!),
                    _buildIntegrityCard(_kpi!),
                    _buildDataTimestamp(_kpi!),
                  ] else
                    SliverToBoxAdapter(
                      child: _buildErrorState(),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.cloud_off_rounded, size: 24, color: AppColors.textHint),
              const SizedBox(width: 10),
              Text(
                _errorMessage ?? 'Data KPI tidak tersedia',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Pastikan Anda terhubung ke internet dan coba lagi.',
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          Center(
            child: ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Coba lagi'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── HEADER ────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return SliverToBoxAdapter(
      child: Container(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 16),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1B2A4A), Color(0xFF2C3E6B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.insights_rounded, color: Colors.white70, size: 14),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'My KPI & Performance',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _showPeriodPicker,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_today_rounded, color: Colors.white70, size: 11),
                    const SizedBox(width: 5),
                    Text(
                      _selectedPeriod.split(' (').first,
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white70, size: 14),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── OVERALL KPI SCORE CARD ────────────────────────────────────────
  Widget _buildOverallCard(KpiDashboard kpi) {
    final score = kpi.overallScore;
    final grade = kpi.overallGrade;

    String scoreLabel;
    if (score >= 90) {
      scoreLabel = 'Sangat Baik';
    } else if (score >= 80) {
      scoreLabel = 'Baik';
    } else if (score >= 70) {
      scoreLabel = 'Cukup';
    } else if (score >= 60) {
      scoreLabel = 'Kurang';
    } else {
      scoreLabel = 'Perlu Perbaikan';
    }

    final scoreColor = score >= 80 ? const Color(0xFF10B981) : score >= 60 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444);

    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 76,
                  height: 76,
                  child: CircularProgressIndicator(
                    value: (score / 100).clamp(0.0, 1.0),
                    strokeWidth: 7,
                    backgroundColor: const Color(0xFFE2E8F0),
                    valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${score.toStringAsFixed(1)}%',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: scoreColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Grade $grade',
                        style: TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          color: scoreColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: scoreColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Pencapaian KPI',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: scoreColor,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Icon(Icons.verified_rounded, size: 16, color: scoreColor),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    scoreLabel,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Skor KPI berdasarkan data kehadiran dan ketepatan waktu dari server.',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.textHint,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── SUMMARY METRICS GRID ──────────────────────────────────────────
  Widget _buildSummaryGrid(KpiDashboard kpi) {
    final att = kpi.attendance;
    final ov = kpi.overtime;
    final wd = kpi.workDuration;

    final List<Map<String, dynamic>> metrics = [
      {
        'title': 'Kehadiran',
        'value': '${att.attendanceRate.toStringAsFixed(1)}%',
        'percent': att.attendanceRate.clamp(0, 100),
        'status': '${att.totalPresent}/${att.totalScheduledDays} hari',
        'icon': Icons.event_available_rounded,
        'color': const Color(0xFF10B981),
        'bg': const Color(0xFFECFDF5),
      },
      {
        'title': 'Ketepatan Waktu',
        'value': '${att.punctualityRate.toStringAsFixed(1)}%',
        'percent': att.punctualityRate.clamp(0, 100),
        'status': '${att.totalLate}x terlambat',
        'icon': Icons.access_time_filled_rounded,
        'color': const Color(0xFF3B82F6),
        'bg': const Color(0xFFEFF6FF),
      },
      {
        'title': 'Total Lembur',
        'value': '${ov.totalHours.toStringAsFixed(1)} jam',
        'percent': ov.requests > 0 ? (ov.approved / ov.requests * 100).clamp(0, 100) : 0.0,
        'status': '${ov.approved}/${ov.requests} disetujui',
        'icon': Icons.trending_up_rounded,
        'color': const Color(0xFF8B5CF6),
        'bg': const Color(0xFFF5F3FF),
      },
      {
        'title': 'Jam Kerja',
        'value': '${wd.totalHours.toStringAsFixed(0)} jam',
        'percent': null,
        'status': '~${wd.avgMinutesPerDay.toStringAsFixed(0)} min/hari',
        'icon': Icons.work_history_rounded,
        'color': const Color(0xFFF59E0B),
        'bg': const Color(0xFFFEF3C7),
      },
    ];

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.5,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final m = metrics[index];
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: m['bg'] as Color,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(m['icon'] as IconData, size: 16, color: m['color'] as Color),
                      ),
                      Text(
                        m['status'] as String,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: m['color'] as Color,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m['value'] as String,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        m['title'] as String,
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
          childCount: metrics.length,
        ),
      ),
    );
  }

  // ── DETAILED KPI BREAKDOWN ────────────────────────────────────────
  Widget _buildDetailedKpiList(KpiDashboard kpi) {
    final att = kpi.attendance;
    final ov = kpi.overtime;
    final it = kpi.integrity;

    final double attendanceScore = (att.attendanceRate / 100 * 25).clamp(0.0, 25.0);
    final double punctualityScore = (att.punctualityRate / 100 * 25).clamp(0.0, 25.0);
    final double overtimeScore = (ov.requests > 0 ? (ov.approved / ov.requests).clamp(0.0, 1.0) * 15.0 : 0.0).clamp(0.0, 15.0);
    final double integrityScore = it.totalViolations == 0 ? 15.0 : it.totalViolations < 3 ? 12.0 : it.totalViolations < 10 ? 8.0 : 4.0;

    final List<Map<String, dynamic>> breakdown = [
      {
        'id': 'KPI-01',
        'name': 'Kedisiplinan & Presensi Kehadiran',
        'description': 'Ketepatan waktu jam masuk kerja dan absensi sesuai shift yang ditentukan.',
        'weight': 25,
        'target': '100%',
        'actual': '${att.punctualityRate.toStringAsFixed(1)}%',
        'score': punctualityScore,
        'maxScore': 25.0,
        'status': punctualityScore >= 22.5 ? 'Sangat Baik' : punctualityScore >= 20 ? 'Baik' : punctualityScore >= 17.5 ? 'Cukup' : 'Kurang',
        'color': const Color(0xFF10B981),
      },
      {
        'id': 'KPI-02',
        'name': 'Kepresangan & Ketersediaan Kerja',
        'description': 'Tingkat kehadiran dan ketersediaan kerja sesuai jadwal yang ditentukan.',
        'weight': 25,
        'target': '100%',
        'actual': '${att.attendanceRate.toStringAsFixed(1)}%',
        'score': attendanceScore,
        'maxScore': 25.0,
        'status': attendanceScore >= 22.5 ? 'Sangat Baik' : attendanceScore >= 20 ? 'Baik' : attendanceScore >= 17.5 ? 'Cukup' : 'Kurang',
        'color': const Color(0xFF3B82F6),
      },
      {
        'id': 'KPI-03',
        'name': 'Produktivitas Lembur',
        'description': 'Total jam lembur yang disetujui terhadap permintaan yang diajukan.',
        'weight': 15,
        'target': '100%',
        'actual': '${ov.totalHours.toStringAsFixed(1)} jam',
        'score': overtimeScore,
        'maxScore': 15.0,
        'status': overtimeScore >= 13.5 ? 'Sangat Baik' : overtimeScore >= 12 ? 'Baik' : overtimeScore >= 10 ? 'Cukup' : 'Kurang',
        'color': const Color(0xFF8B5CF6),
      },
      {
        'id': 'KPI-04',
        'name': 'Integritas & Kepatuhan Absensi',
        'description': 'Minimnya insiden kepatuhan operasional (fake GPS, luar radius, deep fake).',
        'weight': 15,
        'target': '0 pelanggaran',
        'actual': '${it.totalViolations} pelanggaran',
        'score': integrityScore,
        'maxScore': 15.0,
        'status': integrityScore >= 13.5 ? 'Sangat Baik' : integrityScore >= 12 ? 'Baik' : integrityScore >= 10 ? 'Cukup' : 'Kurang',
        'color': const Color(0xFFF59E0B),
      },
    ];

    final double totalScore = breakdown.fold(0.0, (sum, item) => sum + (item['score'] as double));
    final double totalMax = breakdown.fold(0.0, (sum, item) => sum + (item['maxScore'] as double));

    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.format_list_bulleted_rounded, size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Rincian Indikator KPI',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${breakdown.length} Indikator • ${totalScore.toStringAsFixed(1)}/${totalMax.toStringAsFixed(1)}',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textHint),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...breakdown.map((item) {
              final progress = (item['score'] as double) / (item['maxScore'] as double);
              return GestureDetector(
                onTap: () => _showKpiDetail(item),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: (item['color'] as Color).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              item['id'] as String,
                              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: item['color'] as Color),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item['name'] as String,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${(item['score'] as double).toStringAsFixed(1)} / ${item['maxScore'] as double}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(item['color'] as Color),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text('Bobot: ${item['weight']}%', style: const TextStyle(fontSize: 9, color: AppColors.textHint)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Target: ${item['target']} • Realisasi: ${item['actual']}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showKpiDetail(Map<String, dynamic> item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: (item['color'] as Color).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item['id'] as String,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: item['color'] as Color),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      item['status'] as String,
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF10B981)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                item['name'] as String,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                item['description'] as String,
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(child: _kpiStatMini('Bobot', '${item['weight']}%')),
                    Expanded(child: _kpiStatMini('Target', item['target'] as String)),
                    Expanded(child: _kpiStatMini('Realisasi', item['actual'] as String)),
                    Expanded(child: _kpiStatMini('Skor', '${(item['score'] as double).toStringAsFixed(1)} / ${item['maxScore'] as double}')),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiStatMini(String label, String value) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textHint, fontWeight: FontWeight.w500)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
      ],
    );
  }

  // ── INTEGRITY / RISK CARD ─────────────────────────────────────────
  Widget _buildIntegrityCard(KpiDashboard kpi) {
    final it = kpi.integrity;
    final risk = it.riskLevel.toLowerCase();
    Color riskColor;
    IconData riskIcon;
    String riskLabel;
    switch (risk) {
      case 'high':
        riskColor = const Color(0xFFDC2626);
        riskIcon = Icons.warning_rounded;
        riskLabel = 'Risiko Tinggi';
        break;
      case 'medium':
        riskColor = const Color(0xFFF59E0B);
        riskIcon = Icons.error_outline_rounded;
        riskLabel = 'Risiko Sedang';
        break;
      default:
        riskColor = const Color(0xFF22C55E);
        riskIcon = Icons.verified_user_rounded;
        riskLabel = 'Risiko Rendah';
    }

    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: riskColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(riskIcon, size: 15, color: riskColor),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Integritas Absensi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: riskColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(riskLabel, style: TextStyle(color: riskColor, fontSize: 9, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _integrityStat('Fake GPS', it.fakeGpsCount, Icons.gps_off_rounded)),
                Container(width: 1, height: 40, color: AppColors.divider),
                Expanded(child: _integrityStat('Luar Radius', it.outsideRadiusCount, Icons.location_off_rounded)),
                Container(width: 1, height: 40, color: AppColors.divider),
                Expanded(child: _integrityStat('Deep Fake', it.deepFakeCount, Icons.face_retouching_off_rounded)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _integrityStat(String label, int count, IconData icon) {
    final color = count > 0 ? const Color(0xFFDC2626) : AppColors.textHint;
    return Column(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(height: 4),
        Text('$count', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
        Text(label, style: const TextStyle(fontSize: 9, color: AppColors.textSecondary), textAlign: TextAlign.center),
      ],
    );
  }

  // ── DATA TERSAMPUNA ───────────────────────────────────────────────
  Widget _buildDataTimestamp(KpiDashboard kpi) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            const Icon(Icons.access_time_rounded, size: 12, color: AppColors.textHint),
            const SizedBox(width: 4),
            Text(
              'Diperbarui: ${_formatGeneratedAt(kpi.generatedAt)}',
              style: const TextStyle(fontSize: 10, color: AppColors.textHint),
            ),
          ],
        ),
      ),
    );
  }

  String _formatGeneratedAt(String raw) {
    try {
      final dt = DateTime.parse(raw);
      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw;
    }
  }
}
