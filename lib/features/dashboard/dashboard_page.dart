import 'package:material_ui/material_ui.dart';

import '../../core/services/kpi_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/state_panel.dart';
import '../kpi/models/kpi_models.dart';

const _good = Color(0xFF15803D);
const _fair = Color(0xFFB45309);
const _poor = Color(0xFFB91C1C);

/// Angka dengan koma desimal; nol di belakang koma tidak ditulis.
String _number(double value, [int digits = 1]) =>
    value.toStringAsFixed(digits).replaceFirst(RegExp(r'\.0+$'), '').replaceAll('.', ',');

/// Halaman My KPI: tab di beranda, dan juga dibuka dari menu.
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _year = DateTime.now().year;
  KpiDashboard? _kpi;
  bool _isLoading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final year = _year;
    final result = await kpiService.getPersonalKpi(year: year);
    // Jawaban untuk tahun yang sudah diganti pengguna diabaikan.
    if (!mounted || year != _year) return;
    setState(() {
      _kpi = result.success ? result.data : null;
      _error = result.message.isNotEmpty ? result.message : 'Periksa koneksi internet, lalu coba lagi.';
      _isLoading = false;
    });
  }

  void _reload({int? year}) {
    setState(() {
      _year = year ?? _year;
      _isLoading = true;
    });
    _load();
  }

  Future<void> _pickYear() async {
    final thisYear = DateTime.now().year;
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final year in [thisYear, thisYear - 1])
              ListTile(
                title: Text(
                  'Tahun $year',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: year == _year ? FontWeight.w700 : FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                trailing: year == _year ? const Icon(Icons.check_rounded, color: AppColors.primary, size: 20) : null,
                onTap: () => Navigator.pop(sheet, year),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null && picked != _year && mounted) _reload(year: picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                tooltip: 'Kembali',
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: const Text('My KPI'),
        actions: [
          TextButton(
            onPressed: _pickYear,
            style: TextButton.styleFrom(foregroundColor: AppColors.textPrimary),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$_year', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
              ],
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.primary,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (_kpi case final kpi?)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      sliver: SliverList.list(
                        children: [
                          _scoreCard(kpi),
                          const SizedBox(height: 12),
                          ..._metrics(kpi),
                          const SizedBox(height: 12),
                          _indicatorCard(kpi),
                          const SizedBox(height: 12),
                          _integrityCard(kpi.integrity),
                          if (kpi.generatedAt.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Diperbarui ${_timestamp(kpi.generatedAt)}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: StatePanel(
                        icon: Icons.cloud_off_rounded,
                        title: 'KPI belum bisa dimuat',
                        message: _error,
                        onRetry: _reload,
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  static const _cardTitle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary);
  static const _caption = TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4);

  // ── Skor keseluruhan ─────────────────────────────────────────────

  Widget _scoreCard(KpiDashboard kpi) {
    // Tanpa jadwal dan kehadiran, skor nol bukan berarti kinerjanya buruk.
    final hasData = kpi.attendance.totalScheduledDays > 0 || kpi.attendance.totalPresent > 0;
    final score = kpi.overallScore;
    final color = !hasData
        ? AppColors.textSecondary
        : score >= 80
            ? _good
            : score >= 60
                ? _fair
                : _poor;
    return _card(
      child: Row(
        children: [
          SizedBox.square(
            dimension: 88,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: hasData ? (score / 100).clamp(0.0, 1.0) : 0,
                  strokeWidth: 8,
                  strokeCap: StrokeCap.round,
                  backgroundColor: AppColors.border,
                  color: color,
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        hasData ? _number(score) : '–',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Skor KPI', style: _caption),
                const SizedBox(height: 2),
                Text(
                  hasData ? kpi.overallGrade : 'Belum ada data',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color),
                ),
                const SizedBox(height: 4),
                Text(
                  hasData
                      ? 'Dari kehadiran (60%) dan ketepatan waktu (40%).'
                      : 'Belum ada jadwal atau absensi di tahun $_year.',
                  style: _caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Empat angka utama ────────────────────────────────────────────

  List<Widget> _metrics(KpiDashboard kpi) {
    final att = kpi.attendance;
    final overtime = kpi.overtime;
    final work = kpi.workDuration;
    Widget pair(Widget left, Widget right) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [Expanded(child: left), const SizedBox(width: 12), Expanded(child: right)],
          ),
        );
    return [
      pair(
        _metric(Icons.event_available_rounded, const Color(0xFF15803D), 'Kehadiran',
            '${_number(att.attendanceRate)}%', '${att.totalPresent} dari ${att.totalScheduledDays} hari'),
        _metric(Icons.schedule_rounded, const Color(0xFF2563EB), 'Ketepatan Waktu',
            '${_number(att.punctualityRate)}%', '${att.totalLate} kali terlambat'),
      ),
      const SizedBox(height: 12),
      pair(
        _metric(Icons.more_time_rounded, const Color(0xFF7C3AED), 'Lembur',
            '${_number(overtime.totalHours)} jam', '${overtime.approved} dari ${overtime.requests} disetujui'),
        _metric(Icons.work_history_rounded, const Color(0xFFB45309), 'Jam Kerja',
            '${_number(work.totalHours, 0)} jam', 'Rata-rata ${_number(work.avgMinutesPerDay / 60)} jam/hari'),
      ),
    ];
  }

  Widget _metric(IconData icon, Color color, String label, String value, String detail) {
    return _card(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 2),
          Text(detail, style: _caption),
        ],
      ),
    );
  }

  // ── Rincian indikator ────────────────────────────────────────────

  List<_Indicator> _indicators(KpiDashboard kpi) {
    final att = kpi.attendance;
    final overtime = kpi.overtime;
    final violations = kpi.integrity.totalViolations;
    return [
      _Indicator(
        name: 'Ketepatan Waktu',
        description: 'Jam masuk kerja sesuai shift yang ditentukan.',
        weight: 25,
        target: '100%',
        actual: '${_number(att.punctualityRate)}%',
        score: (att.punctualityRate / 100 * 25).clamp(0.0, 25.0),
      ),
      _Indicator(
        name: 'Kehadiran',
        description: 'Kehadiran dibanding jadwal kerja yang ditentukan.',
        weight: 25,
        target: '100%',
        actual: '${_number(att.attendanceRate)}%',
        score: (att.attendanceRate / 100 * 25).clamp(0.0, 25.0),
      ),
      _Indicator(
        name: 'Lembur',
        description: 'Pengajuan lembur yang disetujui dibanding yang diajukan.',
        weight: 15,
        target: '100%',
        actual: '${overtime.approved} dari ${overtime.requests} disetujui',
        score: overtime.requests > 0 ? (overtime.approved / overtime.requests).clamp(0.0, 1.0) * 15 : 0,
      ),
      _Indicator(
        name: 'Kepatuhan Absensi',
        description: 'Absensi tanpa GPS palsu, di luar radius, atau wajah palsu.',
        weight: 15,
        target: '0 pelanggaran',
        actual: '$violations pelanggaran',
        score: violations == 0
            ? 15
            : violations < 3
                ? 12
                : violations < 10
                    ? 8
                    : 4,
      ),
    ];
  }

  Widget _indicatorCard(KpiDashboard kpi) {
    final indicators = _indicators(kpi);
    final total = indicators.fold(0.0, (sum, item) => sum + item.score);
    final max = indicators.fold(0, (sum, item) => sum + item.weight);
    return _card(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Rincian Indikator', style: _cardTitle),
          const SizedBox(height: 2),
          Text('Jumlah nilai ${_number(total)} dari $max', style: _caption),
          const SizedBox(height: 8),
          for (final (index, item) in indicators.indexed) ...[
            if (index > 0) const Divider(height: 1, color: AppColors.border),
            _indicatorRow(item),
          ],
        ],
      ),
    );
  }

  Widget _indicatorRow(_Indicator item) {
    return InkWell(
      onTap: () => _showIndicator(item),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${_number(item.score)} / ${item.weight}',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: item.ratio,
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: AppColors.border,
              color: item.color,
            ),
            const SizedBox(height: 6),
            Text('Realisasi ${item.actual} • Target ${item.target}', style: _caption),
          ],
        ),
      ),
    );
  }

  void _showIndicator(_Indicator item) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(item.name, style: _cardTitle.copyWith(fontSize: 16))),
                  _badge(item.grade, item.color),
                ],
              ),
              const SizedBox(height: 6),
              Text(item.description, style: _caption.copyWith(fontSize: 13)),
              const SizedBox(height: 12),
              const Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 4),
              for (final (label, value) in [
                ('Bobot', '${item.weight}%'),
                ('Target', item.target),
                ('Realisasi', item.actual),
                ('Nilai', '${_number(item.score)} dari ${item.weight}'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(label, style: _caption.copyWith(fontSize: 13))),
                      Text(
                        value,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }

  // ── Integritas absensi ───────────────────────────────────────────

  Widget _integrityCard(KpiIntegrity integrity) {
    final (label, color) = switch (integrity.riskLevel.toLowerCase()) {
      'high' => ('Risiko Tinggi', _poor),
      'medium' => ('Risiko Sedang', _fair),
      _ => ('Risiko Rendah', _good),
    };
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Integritas Absensi', style: _cardTitle)),
              _badge(label, color),
            ],
          ),
          const SizedBox(height: 8),
          _violation(Icons.gps_off_rounded, 'GPS palsu', integrity.fakeGpsCount),
          _violation(Icons.wrong_location_outlined, 'Di luar radius', integrity.outsideRadiusCount),
          _violation(Icons.face_retouching_off_rounded, 'Wajah palsu', integrity.deepFakeCount),
        ],
      ),
    );
  }

  Widget _violation(IconData icon, String label, int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary))),
          Text(
            '$count kali',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: count > 0 ? _poor : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  static String _timestamp(String raw) {
    final time = DateTime.tryParse(raw)?.toLocal();
    if (time == null) return raw;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.day} ${months[time.month - 1]} ${time.year}, ${two(time.hour)}.${two(time.minute)}';
  }
}

/// Satu indikator KPI. [weight] sekaligus nilai tertingginya.
class _Indicator {
  const _Indicator({
    required this.name,
    required this.description,
    required this.weight,
    required this.target,
    required this.actual,
    required this.score,
  });

  final String name;
  final String description;
  final int weight;
  final String target;
  final String actual;
  final double score;

  double get ratio => (score / weight).clamp(0.0, 1.0);

  String get grade => ratio >= 0.9
      ? 'Sangat Baik'
      : ratio >= 0.8
          ? 'Baik'
          : ratio >= 0.7
              ? 'Cukup'
              : 'Kurang';

  Color get color => ratio >= 0.8
      ? _good
      : ratio >= 0.7
          ? _fair
          : _poor;
}
