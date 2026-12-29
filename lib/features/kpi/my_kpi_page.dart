import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/kpi_service.dart';
import 'models/kpi_models.dart';

class MyKpiPage extends StatefulWidget {
  const MyKpiPage({super.key});

  @override
  State<MyKpiPage> createState() => _MyKpiPageState();
}

class _MyKpiPageState extends State<MyKpiPage> {
  KpiDashboard? _kpi;
  bool _isLoading = true;
  String? _errorMessage;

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

    final result = await kpiService.getPersonalKpi();

    if (!mounted) return;

    if (result.success && result.data != null) {
      setState(() {
        _kpi = result.data;
        _isLoading = false;
      });
    } else {
      setState(() {
        _errorMessage = result.message.isNotEmpty ? result.message : 'Gagal memuat data KPI';
        _isLoading = false;
      });
    }
  }

  Future<void> _onRefresh() async {
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _onRefresh,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _errorMessage != null
                  ? _buildErrorState()
                  : _buildContent(),
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.22),
        const Icon(Icons.cloud_off_rounded, size: 56, color: AppColors.textHint),
        const SizedBox(height: 14),
        const Text('Gagal memuat KPI', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(_errorMessage!, style: const TextStyle(fontSize: 12, color: AppColors.textHint), textAlign: TextAlign.center),
        const SizedBox(height: 18),
        Center(
          child: ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded, size: 18),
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
    );
  }

  Widget _buildContent() {
    final kpi = _kpi!;
    final insights = _buildInsights(kpi);

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('My KPI', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text('Periode Tahun ${kpi.year}', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.verified_rounded, size: 12, color: AppColors.primary),
                    const SizedBox(width: 4),
                    Text('Real-time API', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.primary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildScoreHero(kpi),
          const SizedBox(height: 18),
          const Text('Ringkasan Performa', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 10),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.35,
            children: [
              _kpiTile('Kehadiran', '${kpi.attendance.attendanceRate.toStringAsFixed(1)}%', '${kpi.attendance.totalPresent}/${kpi.attendance.totalScheduledDays} hari', Icons.event_available_rounded, const Color(0xFF22C55E), kpi.attendance.attendanceRate / 100),
              _kpiTile('Ketepatan Waktu', '${kpi.attendance.punctualityRate.toStringAsFixed(1)}%', '${kpi.attendance.totalLate}x terlambat', Icons.timer_rounded, const Color(0xFF3B82F6), kpi.attendance.punctualityRate / 100),
              _kpiTile('Total Lembur', kpi.overtime.totalHours.toStringAsFixed(1), '${kpi.overtime.approved}/${kpi.overtime.requests} disetujui', Icons.access_time_filled_rounded, const Color(0xFF8B5CF6), kpi.overtime.requests == 0 ? 0.0 : kpi.overtime.approved / kpi.overtime.requests),
              _kpiTile('Jam Kerja', '${kpi.workDuration.totalHours.toStringAsFixed(0)} jam', '~${kpi.workDuration.avgMinutesPerDay.toStringAsFixed(0)} min/hari', Icons.work_history_rounded, const Color(0xFFF59E0B), null),
            ],
          ),
          const SizedBox(height: 18),
          _buildLeaveQuotaCard(kpi),
          const SizedBox(height: 16),
          _buildPermissionLeaveCard(kpi),
          const SizedBox(height: 16),
          _buildIntegrityCard(kpi),
          const SizedBox(height: 18),
          const Text('Insight Otomatis', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 10),
          ...insights.map((i) => _insightTile(i.icon, i.color, i.text)),
          if (kpi.generatedAt.isNotEmpty) ...[
            const SizedBox(height: 14),
            Center(
              child: Text(
                'Diperbarui: ${_formatGeneratedAt(kpi.generatedAt)}',
                style: const TextStyle(fontSize: 9, color: AppColors.textHint),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Skor hero (lingkaran progres) ────────────────────────────────

  Widget _buildScoreHero(KpiDashboard kpi) {
    final score = kpi.overallScore;
    final grade = kpi.overallGrade;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F1B33), Color(0xFF1B2A4A), Color(0xFF2C3E6B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 124,
            height: 124,
            child: CustomPaint(
              painter: _ProgressRingPainter(
                progress: (score / 100).clamp(0.0, 1.0),
                trackColor: Colors.white.withValues(alpha: 0.15),
                progressColor: const Color(0xFF22C55E),
                strokeWidth: 10,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      score.toStringAsFixed(1),
                      style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '/ 100',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Skor KPI Keseluruhan', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11)),
                const SizedBox(height: 6),
                Text(grade, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, height: 1.1)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFF22C55E).withValues(alpha: 0.22), borderRadius: BorderRadius.circular(20)),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.trending_up_rounded, size: 11, color: Color(0xFFBBF7D0)),
                      SizedBox(width: 3),
                      Text('Realtime dari server', style: TextStyle(color: Color(0xFFBBF7D0), fontSize: 9, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _miniStat('Hadir', '${kpi.attendance.totalPresent} hari', Icons.event_available_rounded),
                _miniStat('Terlambat', '${kpi.attendance.totalLate}x', Icons.timer_off_rounded),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 11, color: Colors.white.withValues(alpha: 0.7)),
          const SizedBox(width: 5),
          Text('$label: ', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 10)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  // ── Tile KPI 2×2 ─────────────────────────────────────────────────

  Widget _kpiTile(String label, String value, String sub, IconData icon, Color color, double? progress) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 32, height: 32,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
                child: Icon(icon, size: 17, color: color),
              ),
              if (progress != null)
                Text(
                  '${(progress * 100).toStringAsFixed(0)}%',
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: color),
                ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary, height: 1.1)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
              const SizedBox(height: 1),
              Text(sub, style: const TextStyle(fontSize: 9, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
              if (progress != null) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 4,
                    backgroundColor: color.withValues(alpha: 0.12),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ── Kuota cuti ───────────────────────────────────────────────────

  Widget _buildLeaveQuotaCard(KpiDashboard kpi) {
    final q = kpi.leaveQuota;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(color: const Color(0xFF8B5CF6).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(7)),
                child: const Icon(Icons.beach_access_rounded, size: 15, color: Color(0xFF8B5CF6)),
              ),
              const SizedBox(width: 10),
              const Text('Kuota Cuti', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
                child: Text('${q.annualRemaining} hari tersisa', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.primary)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _quotaRow('Cuti Tahunan', q.annualUsed, q.annualQuota, q.annualRemaining, const Color(0xFF8B5CF6)),
          const SizedBox(height: 10),
          _quotaRow('Cuti Sakit', q.sickUsed, q.sickQuota, q.sickQuota - q.sickUsed, const Color(0xFFEF4444)),
          if (q.carryForwardDays > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.history_toggle_off_rounded, size: 12, color: AppColors.textSecondary),
                const SizedBox(width: 5),
                Text('Carry forward: ${q.carryForwardDays} hari (${q.carryForwardUsed} terpakai)', style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _quotaRow(String label, int used, int total, int remaining, Color color) {
    final pct = total > 0 ? (used / total).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textPrimary))),
            Text('$used / $total', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            minHeight: 6,
            backgroundColor: color.withValues(alpha: 0.12),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }

  // ── Ijin & cuti (total disetujui) ───────────────────────────────

  Widget _buildPermissionLeaveCard(KpiDashboard kpi) {
    final pl = kpi.permissionLeave;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ijin & Cuti Disetujui', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _permStat('Ijin', pl.permissionCount, Icons.assignment_rounded, const Color(0xFF3B82F6))),
              Container(width: 1, height: 40, color: AppColors.divider),
              Expanded(child: _permStat('Cuti', pl.leaveCount, Icons.beach_access_rounded, const Color(0xFFF59E0B))),
              Container(width: 1, height: 40, color: AppColors.divider),
              Expanded(child: _permStat('Sakit', pl.sickCount, Icons.local_hospital_rounded, const Color(0xFFEF4444))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _permStat(String label, int count, IconData icon, Color color) {
    return Column(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(height: 4),
        Text('$count', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
        Text(label, style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary)),
      ],
    );
  }

  // ── Integritas / risiko ──────────────────────────────────────────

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

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: riskColor.withValues(alpha: 0.3), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(color: riskColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(7)),
                child: Icon(riskIcon, size: 15, color: riskColor),
              ),
              const SizedBox(width: 10),
              const Expanded(child: Text('Integritas Absensi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: riskColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Text(riskLabel, style: TextStyle(color: riskColor, fontSize: 9, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _integrityStat('Fake GPS', it.fakeGpsCount, Icons.gps_off_rounded)),
              Expanded(child: _integrityStat('Luar Radius', it.outsideRadiusCount, Icons.location_off_rounded)),
              Expanded(child: _integrityStat('Deep Fake', it.deepFakeCount, Icons.face_retouching_off_rounded)),
            ],
          ),
        ],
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

  // ── Insight otomatis ────────────────────────────────────────────

  List<_Insight> _buildInsights(KpiDashboard kpi) {
    final insights = <_Insight>[];

    final att = kpi.attendance.attendanceRate;
    if (att >= 95) {
      insights.add(_Insight(Icons.emoji_events_rounded, const Color(0xFFF59E0B),
          'Luar biasa! Kehadiran ${att.toStringAsFixed(1)}% konsisten di atas target.'));
    } else if (att >= 85) {
      insights.add(_Insight(Icons.check_circle_rounded, const Color(0xFF22C55E),
          'Kehadiran baik (${att.toStringAsFixed(1)}%). Pertahankan ritme ini.'));
    } else {
      insights.add(_Insight(Icons.trending_up_rounded, const Color(0xFF3B82F6),
          'Kehadiran ${att.toStringAsFixed(1)}% bisa ditingkatkan. Cek pola keterlambatan.'));
    }

    final late = kpi.lateDetail;
    if (late.count > 0 && late.avgMinutes > 0) {
      insights.add(_Insight(Icons.timer_off_rounded, const Color(0xFFF59E0B),
          'Rata-rata terlambat ${late.avgMinutes.toStringAsFixed(1)} menit (${late.count}x). Target kurangi < 5 menit.'));
    } else {
      insights.add(_Insight(Icons.timer_off_rounded, const Color(0xFF22C55E),
          'Tidak ada keterlambatan tercatat. Disiplin waktu terjaga.'));
    }

    if (kpi.workDuration.totalHours > 0) {
      insights.add(_Insight(Icons.work_history_rounded, const Color(0xFF3B82F6),
          'Total ${kpi.workDuration.totalHours.toStringAsFixed(0)} jam kerja, rata-rata ${kpi.workDuration.avgMinutesPerDay.toStringAsFixed(0)} menit/hari.'));
    }

    if (kpi.leaveQuota.annualRemaining > 0) {
      insights.add(_Insight(Icons.beach_access_rounded, const Color(0xFF8B5CF6),
          'Sisa ${kpi.leaveQuota.annualRemaining} hari cuti tahunan. Rencanakan penggunaannya.'));
    } else {
      insights.add(_Insight(Icons.beach_access_rounded, const Color(0xFFF59E0B),
          'Kuota cuti tahunan habis. Pengajuan berikutnya akan dipotong tahun depan.'));
    }

    if (kpi.integrity.totalViolations == 0) {
      insights.add(_Insight(Icons.verified_user_rounded, const Color(0xFF22C55E),
          'Bersih dari pelanggaran integritas (fake GPS, luar radius, deep fake).'));
    } else {
      insights.add(_Insight(Icons.warning_rounded, const Color(0xFFDC2626),
          'Terdeteksi ${kpi.integrity.totalViolations} pelanggaran. Tingkatkan kepatuhan.'));
    }

    return insights;
  }

  Widget _insightTile(IconData icon, Color color, String text) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30, height: 30,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 11.5, color: AppColors.textPrimary, height: 1.45)),
          ),
        ],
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

class _Insight {
  final IconData icon;
  final Color color;
  final String text;
  _Insight(this.icon, this.color, this.text);
}

/// Painter lingkaran progres dengan track + progress stroke.
class _ProgressRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  _ProgressRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final progressPaint = Paint()
      ..color = progressColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Track penuh
    canvas.drawCircle(center, radius, trackPaint);

    // Arc progress (mulai dari -90° = atas)
    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(rect, startAngle, sweepAngle, false, progressPaint);
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter old) =>
      old.progress != progress || old.trackColor != trackColor || old.progressColor != progressColor || old.strokeWidth != strokeWidth;
}
