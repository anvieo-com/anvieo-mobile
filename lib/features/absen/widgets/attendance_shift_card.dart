import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../models/attendance_shift_model.dart';
import '../utils/attendance_validator.dart';
import 'break_action_sheet.dart';
import '../../../core/theme/app_colors.dart';
import '../../activation/pages/face_capture_page.dart';

/// Komponen UI Kartu Absensi Shift (Blue Card) Interaktif
class AttendanceShiftCard extends StatefulWidget {
  final List<AttendanceShiftModel> shifts;
  final bool isReady;
  final bool isDayOff;
  final bool loadFailed;
  final String userNik;
  final String? userLocation;
  final String? userUnitBisnis;
  final Future<void> Function(AttendanceShiftModel shift)? onCheckIn;
  final Future<void> Function(AttendanceShiftModel shift)? onCheckOut;
  final Future<void> Function(AttendanceShiftModel shift)? onStartBreak;
  final Future<void> Function(AttendanceShiftModel shift)? onFinishBreak;
  final VoidCallback? onRefresh;

  const AttendanceShiftCard({
    super.key,
    required this.shifts,
    this.isReady = true,
    this.isDayOff = false,
    this.loadFailed = false,
    this.userNik = '',
    this.userLocation,
    this.userUnitBisnis,
    this.onCheckIn,
    this.onCheckOut,
    this.onStartBreak,
    this.onFinishBreak,
    this.onRefresh,
  });

  @override
  State<AttendanceShiftCard> createState() => _AttendanceShiftCardState();
}

class _AttendanceShiftCardState extends State<AttendanceShiftCard> {
  late PageController _pageController;
  int _currentPage = 0;
  Timer? _tickerTimer;
  DateTime _currentTzTime =
      AttendanceValidator.getNowInEmployeeTimezone('Asia/Jakarta');

  @override
  void initState() {
    super.initState();
    _currentPage = _findActiveShiftIndex();
    _pageController = PageController(initialPage: _currentPage);

    // Timer realtime 1 detik untuk durasi kerja & jam
    _tickerTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          final tz = widget.shifts.isNotEmpty
              ? widget.shifts[_currentPage.clamp(0, widget.shifts.length - 1)].employeeTimezone
              : 'Asia/Jakarta';
          _currentTzTime = AttendanceValidator.getNowInEmployeeTimezone(tz);
        });
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoJumpToActiveShift();
    });
  }

  @override
  void didUpdateWidget(covariant AttendanceShiftCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isReady && widget.isReady) {
      _autoJumpToActiveShift();
    }
  }

  @override
  void dispose() {
    _tickerTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  /// Mencari indeks shift pertama yang belum selesai checkout
  int _findActiveShiftIndex() {
    if (widget.shifts.isEmpty) return 0;
    for (int i = 0; i < widget.shifts.length; i++) {
      if (!widget.shifts[i].isCompleted) {
        return i;
      }
    }
    return 0;
  }

  void _autoJumpToActiveShift() {
    if (!widget.isReady || widget.shifts.isEmpty) return;
    for (final s in widget.shifts) {
      debugPrint(
        '[SHIFT] ${s.shiftName}: kerja=${s.displayWorkHours}, '
        'scan-in=${s.checkInStart}-${s.checkInFinish} '
        '(efektif=${s.effectiveCheckInFinish}), '
        'scan-out=${s.checkOutStart}-${s.checkOutFinish}',
      );
    }
    final activeIndex = _findActiveShiftIndex();
    if (activeIndex != _currentPage && _pageController.hasClients) {
      _pageController.animateToPage(
        activeIndex,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
      setState(() => _currentPage = activeIndex);
    }
  }

  AttendanceShiftModel? get _currentShift {
    if (widget.shifts.isEmpty) return null;
    return widget.shifts[_currentPage.clamp(0, widget.shifts.length - 1)];
  }

  // ──────────────────────────────────────────────
  // BUTTON HANDLERS & VALIDATIONS
  // ──────────────────────────────────────────────

  Future<void> _handleCheckIn(AttendanceShiftModel shift) async {
    if (!widget.isReady) return;

    // 1. Validasi Sekuensial & Jendela Waktu
    final validation = AttendanceValidator.canCheckInShift(
      widget.shifts,
      _currentPage,
      _currentTzTime,
    );

    if (!validation.isValid) {
      _showWarningSnackBar(validation.message ?? 'Check-in tidak dapat dilakukan saat ini.');
      return;
    }

    // 2. Validasi Biometrik Template Wajah.
    //    Jika belum terdaftar: ambil wajah → simpan ke server → simpan ke
    //    SQLite untuk verifikasi. Setelah berhasil, lanjut check-in ke peta.
    if (widget.userNik.isNotEmpty) {
      final hasFace = await AttendanceValidator.hasFaceTemplate(widget.userNik);
      if (!hasFace && mounted) {
        final shouldRegister = await _showFaceRegistrationDialog();
        if (shouldRegister != true) return;
        if (!mounted) return;

        final registered = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => FaceCapturePage(nik: widget.userNik),
          ),
        );
        widget.onRefresh?.call();
        if (registered != true) return;
      }
    }

    // 3. Eksekusi Check-In → halaman peta pilih lokasi absensi → selfie
    // HARUS di-await agar context tetap valid selama seluruh alur navigasi
    // (CheckinMapPage → CheckinSelfiePage → clockIn API) berlangsung.
    await widget.onCheckIn?.call(shift);
  }

  Future<void> _handleCheckOut(AttendanceShiftModel shift) async {
    if (!widget.isReady) return;

    // 1. Validasi Jendela Waktu Check-Out
    final inWindow = AttendanceValidator.isInCheckOutTimeWindow(shift, _currentTzTime);
    if (!inWindow) {
      _showWarningSnackBar(
        'Di luar jendela jam check-out (${shift.checkOutStart} - ${shift.checkOutFinish}).',
      );
      return;
    }

    // 2. Proteksi Re-Checkout jika sudah pernah checkout sebelumnya
    if (shift.isCheckedOut) {
      final confirm = await _showReCheckoutConfirmDialog();
      if (confirm != true) return;
    }

    // 3. Eksekusi Check-Out
    if (widget.onCheckOut != null) {
      await widget.onCheckOut!(shift);

      // Auto-slide ke shift berikutnya jika ada
      if (mounted && _currentPage < widget.shifts.length - 1) {
        _pageController.animateToPage(
          _currentPage + 1,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  void _handleBreak(AttendanceShiftModel shift) {
    if (!widget.isReady) return;
    BreakActionSheet.show(
      context,
      shift: shift,
      onStartBreak: () async {
        await widget.onStartBreak?.call(shift);
      },
      onFinishBreak: () async {
        await widget.onFinishBreak?.call(shift);
      },
    );
  }

  void _showWarningSnackBar(String message) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFD97706), // Kuning Warning
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<bool?> _showReCheckoutConfirmDialog() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.edit_note_rounded, color: Color(0xFF0066CC)),
            SizedBox(width: 8),
            Text('Ubah Data Pulang?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
        content: const Text(
          'Absen pulang sudah masuk. Anda masih bisa mengubah data jika ada yang salah sebelum batas waktu habis.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Lanjut Check-Out'),
          ),
        ],
      ),
    );
  }

  Future<bool?> _showFaceRegistrationDialog() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.face_retouching_natural_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Text('Pendaftaran Wajah', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
        content: const Text(
          'Data biometrik wajah Anda belum terdaftar. Daftarkan wajah Anda terlebih dahulu — '
          'setelah tersimpan di server, Anda akan langsung melanjutkan check-in.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFF2563EB)),
            child: const Text('Nanti', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Daftar Sekarang'),
          ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────
  // UI BUILD
  // ──────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (widget.isDayOff || widget.shifts.isEmpty) {
      return _buildEmptyCard();
    }

    final hasMultipleShifts = widget.shifts.length > 1;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF1A1F3D), // Deep dark navy
            Color(0xFF232A4E), // Dark midnight blue
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A1F3D).withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Subtle background decorative glow circle
          Positioned(
            right: -20,
            top: -20,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top header for Multi-Shift pagination
                if (hasMultipleShifts) _buildMultiShiftHeader(),

                // Carousel content or Single card content
                if (hasMultipleShifts)
                  _buildShiftCarousel()
                else
                  _buildShiftBody(widget.shifts.first),

                const SizedBox(height: 5),

                // Action Buttons Area
                if (_currentShift != null) _buildActionButtons(_currentShift!),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShiftCarousel() {
    return Stack(
      children: [
        // Ukur konten tertinggi agar halaman yang digeser muat saat teks membesar.
        for (final shift in widget.shifts)
          Visibility(
            visible: false,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: _buildShiftBody(shift),
          ),
        Positioned.fill(
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.shifts.length,
            onPageChanged: (i) => setState(() => _currentPage = i),
            itemBuilder: (context, index) => Align(
              alignment: Alignment.topLeft,
              child: _buildShiftBody(widget.shifts[index]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMultiShiftHeader() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.layers_rounded, color: Colors.white70, size: 11),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Shift ${_currentPage + 1} dari ${widget.shifts.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Dot indicator
          Row(
            children: List.generate(widget.shifts.length, (idx) {
              final isCurrent = idx == _currentPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: isCurrent ? 14 : 5,
                height: 4.5,
                decoration: BoxDecoration(
                  color: isCurrent ? Colors.white : Colors.white38,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildShiftBody(AttendanceShiftModel shift) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 11, child: _buildLeftColumn(shift)),
          Container(
            width: 1,
            color: Colors.white.withValues(alpha: 0.16),
            margin: const EdgeInsets.symmetric(horizontal: 8),
          ),
          Expanded(flex: 9, child: _buildRightColumn(shift)),
        ],
      ),
    );
  }

  Widget _buildLeftColumn(AttendanceShiftModel shift) {
    final workDuration = AttendanceValidator.calculateWorkDuration(shift, _currentTzTime);
    final isCheckedIn = shift.isCheckedIn;
    final breakTimes = (shift.breakStart.trim(), shift.breakFinish.trim());
    final breakSchedule = switch (breakTimes) {
      ('', '') => 'Jadwal istirahat belum diatur',
      ('', final finish) => 'Istirahat sampai $finish',
      (final start, '') => 'Istirahat mulai $start',
      _ => 'Istirahat ${shift.displayBreakSchedule}',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Check-in & Check-out Badges
        Wrap(
          spacing: 5,
          runSpacing: 4,
          children: [
            _attendanceBadge(
              label: 'Check In',
              icon: Icons.login_rounded,
              time: shift.displayCheckInTime,
              color: const Color(0xFF117A46),
            ),
            _attendanceBadge(
              label: 'Check Out',
              icon: Icons.logout_rounded,
              time: shift.displayCheckOutTime,
              color: const Color(0xFFBE2938),
            ),
          ],
        ),
        const SizedBox(height: 5),

        // Realtime Work Duration Timer
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            isCheckedIn
                ? AttendanceValidator.formatDuration(workDuration)
                : '00:00:00',
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
              letterSpacing: 1.0,
              height: 1,
            ),
          ),
        ),
        const SizedBox(height: 3),

        // Break schedule
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.coffee_rounded, size: 12, color: Colors.white70),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                breakSchedule,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),

        // Shift Badge
        _shiftBadge(shift.shiftName),
      ],
    );
  }

  Widget _attendanceBadge({
    required String label,
    required IconData icon,
    required String time,
    required Color color,
  }) {
    return Semantics(
      label: label,
      value: time == '--:--' ? 'Belum tercatat' : time,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: Colors.white),
            const SizedBox(width: 3),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  time,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                    height: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shiftBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Color(0xFF1A1F3D),
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          height: 1.1,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildRightColumn(AttendanceShiftModel shift) {
    // Tanggal diambil dari attendance_date record absensi shift ini,
    // fallback ke waktu berjalan jika record tidak punya tanggal.
    final shiftDate = _parseShiftDate(shift.attendanceDate);
    final dateStr =
        AttendanceValidator.formatDateIndonesian(shiftDate ?? _currentTzTime);
    // Lokasi REAL hanya ada setelah karyawan melakukan Check-In
    // (clock_in_address disimpan server/SQLite saat clock-in).
    // Sebelum check-in, tampilkan "-" — JANGAN fallback ke lokasi gudang/cabang
    // milik user karena itu bukan bukti lokasi absensi.
    final checkedInAddress = shift.clockInAddress?.trim() ?? '';
    final location = checkedInAddress.isNotEmpty ? checkedInAddress : '-';
    final unitBisnis = widget.userUnitBisnis ?? shift.unitBisnis;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _infoCol(Icons.calendar_today_rounded, 'Tanggal', dateStr),
        const SizedBox(height: 3),
        _infoCol(Icons.location_on_rounded, 'Lokasi', location, isEllipsis: true),
        const SizedBox(height: 3),
        _infoCol(Icons.business_rounded, 'Unit', unitBisnis, isEllipsis: true),
      ],
    );
  }

  DateTime? _parseShiftDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }

  Widget _infoCol(IconData icon, String label, String value, {bool isEllipsis = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 10, color: Colors.white.withValues(alpha: 0.6)),
        const SizedBox(width: 4.5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 7.5,
                  height: 1,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                ),
                maxLines: isEllipsis ? 1 : null,
                overflow: isEllipsis ? TextOverflow.ellipsis : TextOverflow.visible,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ──────────────────────────────────────────────
  // ACTION BUTTONS AREA
  // ──────────────────────────────────────────────

  Widget _buildActionButtons(AttendanceShiftModel shift) {
    if (!widget.isReady) {
      return SizedBox(
        width: double.infinity,
        height: 36,
        child: ElevatedButton(
          onPressed: null,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white24,
            disabledBackgroundColor: Colors.white12,
            disabledForegroundColor: Colors.white60,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            elevation: 0,
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.8, color: Colors.white70),
              ),
              SizedBox(width: 8),
              Text('Memuat data shift...', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }

    final isCheckedIn = shift.isCheckedIn;

    if (!isCheckedIn) {
      // ── Kondisi Belum Check-in ──
      // Tombol SELALU tampil; disable di luar jendela jam scan-in
      // dengan keterangan jelas kenapa tidak bisa ditekan.
      final inWindow = AttendanceValidator.isInCheckInTimeWindow(shift, _currentTzTime);
      return Column(
        children: [
          SizedBox(
            width: double.infinity,
            height: 36,
            child: ElevatedButton.icon(
              onPressed: inWindow ? () => _handleCheckIn(shift) : null,
              icon: const Icon(Icons.login_rounded, size: 15),
              label: const Text('Check-In'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF22C55E),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.white12,
                disabledForegroundColor: Colors.white38,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
                textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            inWindow
                ? 'Batas absen pukul ${shift.displayCheckInWindow}.'
                : 'Di luar jam absen. Check-In dibuka pukul ${shift.displayCheckInWindow}.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: inWindow
                  ? Colors.white.withValues(alpha: 0.75)
                  : Colors.white.withValues(alpha: 0.55),
              fontSize: 8.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    // ── Kondisi Sudah Check-in: Break (22%) + Check-out (78%) ──
    final isBreakActive = shift.isBreakActive;
    final hasFinishedBreak = shift.hasFinishedBreak;
    final outInWindow = AttendanceValidator.isInCheckOutTimeWindow(shift, _currentTzTime);

    return Column(
      children: [
        Row(
          children: [
            // Tombol Break / Istirahat
            Expanded(
              flex: 22,
              child: SizedBox(
                height: 36,
                child: Tooltip(
                  message: hasFinishedBreak
                      ? 'Istirahat sudah selesai'
                      : (isBreakActive ? 'Selesaikan Istirahat' : 'Mulai Istirahat'),
                  child: ElevatedButton(
                    onPressed: hasFinishedBreak ? null : () => _handleBreak(shift),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isBreakActive
                          ? const Color(0xFFEF4444)
                          : Colors.white.withValues(alpha: 0.22),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.white10,
                      disabledForegroundColor: Colors.white30,
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isBreakActive
                              ? Colors.redAccent
                              : Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      elevation: 0,
                    ),
                    child: Icon(
                      Icons.coffee_rounded,
                      size: 16,
                      color: isBreakActive ? Colors.white : (hasFinishedBreak ? Colors.white38 : Colors.white),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Tombol Check-out Merah — tetap tampil, disable di luar jam
            Expanded(
              flex: 78,
              child: SizedBox(
                height: 36,
                child: ElevatedButton.icon(
                  onPressed: outInWindow ? () => _handleCheckOut(shift) : null,
                  icon: const Icon(Icons.logout_rounded, size: 15),
                  label: Text(shift.isCheckedOut ? 'Ubah Check-Out' : 'Check-Out'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.white12,
                    disabledForegroundColor: Colors.white38,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                    textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (!outInWindow) ...[
          const SizedBox(height: 5),
          Text(
            shift.isCheckedOut
                ? 'Ubah Check-Out hanya bisa pukul ${shift.checkOutStart}-${shift.checkOutFinish}.'
                : 'Di luar jam absen. Check-Out dibuka pukul ${shift.checkOutStart}-${shift.checkOutFinish}.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 8.5, fontWeight: FontWeight.w500),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyCard() {
    // Kartu putih: hari libur, tidak ada jadwal, atau jadwal gagal dimuat.
    final icon = widget.isDayOff
        ? Icons.weekend_rounded
        : widget.loadFailed
            ? Icons.cloud_off_rounded
            : Icons.event_busy_rounded;
    final color = widget.isDayOff ? const Color(0xFF3B82F6) : const Color(0xFF94A3B8);
    final message = widget.isDayOff
        ? 'Hari Libur'
        : widget.loadFailed
            ? 'Jadwal shift belum bisa dimuat'
            : 'Tidak ada jadwal shift untuk hari ini';
    final subtitle = widget.isDayOff
        ? 'Selamat beristirahat!'
        : (widget.loadFailed ? 'Periksa koneksi, lalu tarik layar untuk memuat ulang' : null);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Center(
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 9),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
