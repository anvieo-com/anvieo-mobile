import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/database/attendance_database.dart';
import '../../core/services/attendance_service.dart';
import '../../core/services/pengajuan_service.dart';
import 'models/attendance_shift_model.dart';
import 'pages/checkin_map_page.dart';
import 'pages/checkin_selfie_page.dart';
import 'utils/attendance_validator.dart';

class AbsenPage extends StatefulWidget {
  const AbsenPage({super.key});

  @override
  State<AbsenPage> createState() => _AbsenPageState();
}

class _AbsenPageState extends State<AbsenPage> {
  DateTime _focusedMonth = DateTime.now();
  DateTime _selectedDate = DateTime.now();
  bool _loading = true;

  List<Map<String, dynamic>> _todayShifts = [];
  Map<String, List<Map<String, dynamic>>> _monthData = {};
  Map<String, int> _faceAnomalyCounts = {};
  List<Map<String, dynamic>> _ijinList = [];
  List<Map<String, dynamic>> _cutiList = [];
  String? _apiMessage;
  bool _isDayOff = false;

  static const _cGreen = Color(0xFF22C55E);
  static const _cYellow = Color(0xFFF59E0B);
  static const _cRed = Color(0xFFEF4444);
  static const _cBlue = Color(0xFF3B82F6);
  static const _cGray = Color(0xFF9CA3AF);

  int _asInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    return int.tryParse(value.toString()) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = _loading || (_todayShifts.isEmpty && _monthData.isEmpty));

    try {
      final apiRes = await attendanceService.getTodayAttendance();
      if (apiRes.success && apiRes.data != null) {
        final data = apiRes.data as Map<String, dynamic>;
        _isDayOff = data['is_day_off'] == true;
        _apiMessage = apiRes.message;
      }

      _todayShifts = (await AttendanceDatabase.getTodayAllShifts())
          .map(AttendanceDatabase.dbRowToRecord)
          .toList();

      await _loadMonthlyHistory();

      // Load Ijin, Lembur, Dinas & Sakit
      try {
        final ijinRes = await pengajuanService.listIjin(page: 1, perPage: 100);
        if (ijinRes.success && ijinRes.data is Map<String, dynamic>) {
          final items = (ijinRes.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
          _ijinList = items.whereType<Map<String, dynamic>>().toList();
        }
      } catch (_) {}

      // Load Cuti
      try {
        final cutiRes = await pengajuanService.listCuti(page: 1, perPage: 100);
        if (cutiRes.success && cutiRes.data is Map<String, dynamic>) {
          final items = (cutiRes.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
          _cutiList = items.whereType<Map<String, dynamic>>().toList();
        }
      } catch (_) {}
    } catch (e) {
      if (mounted) _showSnackBar('Gagal memuat data: $e', false);
    }

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadMonthData() async {
    try {
      await _loadMonthlyHistory();

      try {
        final ijinRes = await pengajuanService.listIjin(page: 1, perPage: 100);
        if (ijinRes.success && ijinRes.data is Map<String, dynamic>) {
          final items = (ijinRes.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
          _ijinList = items.whereType<Map<String, dynamic>>().toList();
        }
      } catch (_) {}

      try {
        final cutiRes = await pengajuanService.listCuti(page: 1, perPage: 100);
        if (cutiRes.success && cutiRes.data is Map<String, dynamic>) {
          final items = (cutiRes.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
          _cutiList = items.whereType<Map<String, dynamic>>().toList();
        }
      } catch (_) {}
    } catch (e) {
      if (mounted) _showSnackBar('Gagal memuat riwayat: $e', false);
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadMonthlyHistory() async {
    final month = _focusedMonth;
    final prefix = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final response = await attendanceService.getAttendanceHistory(
      '$prefix-01',
      '$prefix-${lastDay.toString().padLeft(2, '0')}',
      includeFaceAnomalies: true,
    );
    final records = await AttendanceDatabase.getAttendanceMapByMonth(
      month.year,
      month.month,
    );
    if (!mounted || _focusedMonth != month) return;
    _monthData = records;
    if (response.success) {
      final counts = response.meta?['face_anomaly_counts'];
      _faceAnomalyCounts = {
        if (counts is Map)
          for (final entry in counts.entries)
            if (entry.key is String && entry.value is int)
              entry.key as String: entry.value as int,
      };
    }
  }

  bool _wasVisible = true;

  /// Tab ini tetap hidup di IndexedStack. Muat ulang saat dibuka lagi supaya
  /// absen dari Beranda tidak tampil "Pending" dengan tombol Check-In di sini.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = Visibility.of(context);
    if (visible && !_wasVisible) _loadData();
    _wasVisible = visible;
  }

  List<Map<String, dynamic>> _getPermitsForDate(String dateStr) {
    return _ijinList.where((item) {
      final rawDate = (item['date'] ?? item['start_date'] ?? item['created_at'] ?? '').toString();
      final formatted = rawDate.split('T').first.split(' ').first.trim();
      return formatted == dateStr;
    }).toList();
  }

  List<Map<String, dynamic>> _getLeavesForDate(String dateStr) {
    return _cutiList.where((item) {
      final start = (item['start_date']?.toString() ?? '').split('T').first.split(' ').first.trim();
      final end = (item['end_date']?.toString() ?? start).split('T').first.split(' ').first.trim();
      if (start.isEmpty) return false;
      return dateStr.compareTo(start) >= 0 && (end.isEmpty || dateStr.compareTo(end) <= 0);
    }).toList();
  }

  Future<void> _doClockIn(Map<String, dynamic> shift) async {
    final shiftModel = _toShiftModel(shift);
    final shiftId = int.tryParse(shiftModel.idShift.toString());
    final result = await Navigator.push<CheckinLocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckinMapPage(shiftName: shiftModel.shiftName),
      ),
    );
    if (!mounted || result == null) return;

    String? selfieImage;
    if (mounted) {
      selfieImage = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => CheckinSelfiePage(
            isCheckOut: false,
            shiftId: shiftId,
            shiftName: shiftModel.shiftName,
            locationName: result.name,
            workHours: shiftModel.displayWorkHours.isNotEmpty ? shiftModel.displayWorkHours : shiftModel.displayCheckInWindow,
          ),
        ),
      );
    }
    if (!mounted) return;
    if (selfieImage == null) {
      await _loadMonthData();
      return;
    }

    setState(() => _loading = true);
    try {
      final res = await attendanceService.clockIn(
        lat: result.userLat,
        lng: result.userLng,
        address: result.name,
        gpsAccuracy: result.accuracyMeters,
        shiftId: shiftId,
        isFakeGps: result.isFakeGps,
        realLat: result.realLat,
        realLng: result.realLng,
        fakeAppPackage: result.fakeAppPackage,
        fakeAppName: result.fakeAppName,
        clockInImageId: selfieImage,
      );
      if (mounted) {
        _showSnackBar(res.success ? 'Check-in berhasil di ${result.name}!' : res.message, res.success);
        if (res.success) await _loadData();
      }
    } catch (e) {
      if (mounted) _showSnackBar('Check-in gagal: $e', false);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _doClockOut(Map<String, dynamic> shift) async {
    final shiftModel = _toShiftModel(shift);
    final shiftId = int.tryParse(shiftModel.idShift.toString());
    final result = await Navigator.push<CheckinLocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckinMapPage(shiftName: shiftModel.shiftName),
      ),
    );
    if (!mounted || result == null) return;

    String? selfieImage;
    if (mounted) {
      selfieImage = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => CheckinSelfiePage(
            isCheckOut: true,
            shiftId: shiftId,
            shiftName: shiftModel.shiftName,
            locationName: result.name,
            workHours: shiftModel.displayWorkHours.isNotEmpty ? shiftModel.displayWorkHours : shiftModel.displayCheckInWindow,
          ),
        ),
      );
    }
    if (!mounted) return;
    if (selfieImage == null) {
      await _loadMonthData();
      return;
    }

    setState(() => _loading = true);
    try {
      final res = await attendanceService.clockOut(
        lat: result.userLat,
        lng: result.userLng,
        address: result.name,
        gpsAccuracy: result.accuracyMeters,
        shiftId: shiftId,
        isFakeGps: result.isFakeGps,
        realLat: result.realLat,
        realLng: result.realLng,
        fakeAppPackage: result.fakeAppPackage,
        fakeAppName: result.fakeAppName,
        clockOutImageId: selfieImage,
      );
      if (mounted) {
        _showSnackBar(res.success ? 'Check-out berhasil di ${result.name}!' : res.message, res.success);
        if (res.success) await _loadData();
      }
    } catch (e) {
      if (mounted) _showSnackBar('Check-out gagal: $e', false);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _showSnackBar(String msg, bool success) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(success ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: Colors.white, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white))),
      ]),
      backgroundColor: success ? _cGreen : _cRed,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  /// Konversi record absensi (bentuk API/SQLite bersarang) menjadi model shift
  /// agar validasi jendela memakai aturan yang SAMA dengan kartu di Home
  /// (timezone karyawan, batas scan ketat, dukungan shift lintas tengah malam).
  AttendanceShiftModel _toShiftModel(Map<String, dynamic> record) {
    final raw = record['shift'];
    final shift = raw is Map
        ? raw.map((k, v) => MapEntry(k.toString(), v))
        : <String, dynamic>{};
    return AttendanceShiftModel(
      idShift: shift['id'],
      shiftName: shift['name']?.toString() ?? 'Shift',
      checkInStart: shift['in_scan_start']?.toString() ?? '',
      checkInFinish: shift['in_scan_end']?.toString() ?? '',
      checkOutStart: shift['out_scan_start']?.toString() ?? '',
      checkOutFinish: shift['out_scan_end']?.toString() ?? '',
      breakStart: shift['break_start']?.toString() ?? '',
      breakFinish: shift['break_end']?.toString() ?? '',
      shiftStart: shift['start_time']?.toString() ?? '',
      shiftEnd: shift['end_time']?.toString() ?? '',
      employeeTimezone: record['employee_timezone']?.toString() ?? 'Asia/Jakarta',
      clockIn: record['clock_in']?.toString(),
      clockOut: record['clock_out']?.toString(),
      attendanceDate: record['attendance_date']?.toString(),
    );
  }

  String _formatClockTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '-';
    final trimmed = raw.trim();
    if (trimmed == '-' || trimmed == '--:--') return '-';
    try {
      final dt = DateTime.tryParse(trimmed);
      if (dt != null) {
        final local = dt.toLocal();
        return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      }
    } catch (_) {}
    if (trimmed.contains('T')) {
      final parts = trimmed.split('T');
      if (parts.length > 1) {
        final timePart = parts[1].split('+').first.split('-').first.split('Z').first;
        final hm = timePart.split(':');
        if (hm.length >= 2) return '${hm[0].padLeft(2, '0')}:${hm[1].padLeft(2, '0')}';
      }
    }
    if (trimmed.contains(' ')) {
      final parts = trimmed.split(' ');
      if (parts.length > 1) {
        final hm = parts[1].split(':');
        if (hm.length >= 2) return '${hm[0].padLeft(2, '0')}:${hm[1].padLeft(2, '0')}';
      }
    }
    final hm = trimmed.split(':');
    if (hm.length >= 2) return '${hm[0].padLeft(2, '0')}:${hm[1].padLeft(2, '0')}';
    return trimmed;
  }

  bool _isInClockInWindow(Map<String, dynamic> shift) =>
      AttendanceValidator.isInCheckInTimeWindow(_toShiftModel(shift));

  bool _isInClockOutWindow(Map<String, dynamic> shift) =>
      AttendanceValidator.isInCheckOutTimeWindow(_toShiftModel(shift));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _loadData,
              color: AppColors.primary,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  _buildHeader(),
                  _buildCalendarSection(),
                  _buildDayDetailSection(),
                ],
              ),
            ),
    );
  }

  // ── HEADER ──────────────────────────────────────────────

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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.history_rounded, color: Colors.white70, size: 14),
                  SizedBox(width: 6),
                  Text('Riwayat Absensi', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: (_isDayOff ? _cBlue : _cGreen).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.circle, color: _isDayOff ? _cBlue : _cGreen, size: 7),
                  const SizedBox(width: 5),
                  Text(
                    _isDayOff ? 'Hari Libur' : '${_todayShifts.length} Shift Hari Ini',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── CALENDAR ────────────────────────────────────────────

  Widget _buildCalendarSection() {
    final months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_month_rounded, size: 16, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${months[_focusedMonth.month - 1]} ${_focusedMonth.year}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded, size: 20, color: AppColors.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    setState(() => _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1));
                    _loadMonthData();
                  },
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    setState(() => _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1));
                    _loadMonthData();
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _legendItem(_cGreen, 'Hadir'),
                  const SizedBox(width: 10),
                  _legendItem(_cYellow, 'Telat'),
                  const SizedBox(width: 10),
                  _legendItem(_cBlue, 'Ijin/Lembur'),
                  const SizedBox(width: 10),
                  _legendItem(const Color(0xFF8B5CF6), 'Cuti'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _buildCalendarGrid(),
          ],
        ),
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 8, color: AppColors.textHint, fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _buildCalendarGrid() {
    final firstDay = _focusedMonth.weekday % 7;
    final daysInMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final today = DateTime.now();

    return Column(
      children: [
        Row(
          children: ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab']
              .map((d) => Expanded(child: Center(child: Text(d, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: AppColors.textHint)))))
              .toList(),
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < (daysInMonth + firstDay + 6) ~/ 7; row++)
          Row(
            children: List.generate(7, (col) {
              final dayIndex = row * 7 + col - firstDay + 1;
              if (dayIndex < 1 || dayIndex > daysInMonth) return const Expanded(child: SizedBox(height: 36));
              return Expanded(child: _buildDayCell(dayIndex, today));
            }),
          ),
      ],
    );
  }

  Widget _buildDayCell(int day, DateTime today) {
    final dateStr = '${_focusedMonth.year}-${_focusedMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    final dayRecords = _monthData[dateStr];
    final dayPermits = _getPermitsForDate(dateStr);
    final dayLeaves = _getLeavesForDate(dateStr);
    final isSelected = _selectedDate.day == day && _selectedDate.month == _focusedMonth.month && _selectedDate.year == _focusedMonth.year;
    final isToday = day == today.day && _focusedMonth.month == today.month && _focusedMonth.year == today.year;
    final isSunday = DateTime(_focusedMonth.year, _focusedMonth.month, day).weekday == 7;

    Color? bgColor;
    Color textColor = AppColors.textPrimary;
    final List<Color> dots = [];

    if (dayRecords != null && dayRecords.isNotEmpty) {
      final hasLate = dayRecords.any((r) => r['is_late'] == 1 || r['is_late'] == true);
      final hasPresent = dayRecords.any((r) {
        final cin = (r['clock_in'] ?? r['in_time'] ?? r['check_in'])?.toString();
        return r['status'] == 'present' || (cin != null && cin.isNotEmpty && cin != '-' && cin != '--:--');
      });
      if (hasLate) {
        dots.add(_cYellow);
      } else if (hasPresent) {
        dots.add(_cGreen);
      } else {
        dots.add(_cGray);
      }
    }
    if (dayPermits.isNotEmpty) {
      dots.add(_cBlue);
    }
    if (dayLeaves.isNotEmpty) {
      dots.add(const Color(0xFF8B5CF6));
    }

    if (isSelected) {
      bgColor = AppColors.primary;
      textColor = Colors.white;
    } else if (isSunday) {
      textColor = AppColors.textHint;
    }

    return GestureDetector(
      onTap: () => setState(() => _selectedDate = DateTime(_focusedMonth.year, _focusedMonth.month, day)),
      child: Container(
        height: 36,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: isToday && !isSelected ? Border.all(color: AppColors.primary, width: 1.5) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$day', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor)),
            if (dots.isNotEmpty && !isSelected) ...[
              const SizedBox(height: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: dots.take(3).map((c) => Container(
                  width: 3.5,
                  height: 3.5,
                  margin: const EdgeInsets.symmetric(horizontal: 0.8),
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                )).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── DAY DETAIL ──────────────────────────────────────────

  Widget _buildDayDetailSection() {
    final dateStr = '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
    final isToday = _selectedDate.year == DateTime.now().year &&
        _selectedDate.month == DateTime.now().month &&
        _selectedDate.day == DateTime.now().day;

    final weekdays = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
    final months = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
    final wd = weekdays[DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day).weekday - 1];
    final dateDisplay = '$wd, ${_selectedDate.day} ${months[_selectedDate.month - 1]} ${_selectedDate.year}';

    List<Map<String, dynamic>> records;
    if (isToday) {
      if (_todayShifts.isNotEmpty) {
        records = _todayShifts;
      } else {
        records = (_monthData[dateStr] ?? []).map((r) => Map<String, dynamic>.from(r)).toList();
      }
    } else {
      records = (_monthData[dateStr] ?? []).map((r) => Map<String, dynamic>.from(r)).toList();
    }

    final dayPermits = _getPermitsForDate(dateStr);
    final dayLeaves = _getLeavesForDate(dateStr);
    final rejectedSelfies = _faceAnomalyCounts[dateStr] ?? 0;
    final hasAnyActivity = records.isNotEmpty || dayPermits.isNotEmpty ||
        dayLeaves.isNotEmpty || rejectedSelfies > 0;

    if (!hasAnyActivity) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 2))],
            ),
            child: Column(
              children: [
                Icon(
                  (isToday && _isDayOff) ? Icons.weekend_rounded : Icons.event_available_outlined,
                  size: 36,
                  color: (isToday && _isDayOff) ? _cBlue : AppColors.textHint.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 10),
                Text(dateDisplay, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                const SizedBox(height: 4),
                Text(
                  (isToday && _isDayOff) ? 'Hari Libur' : 'Tidak ada jadwal shift atau pengajuan',
                  style: TextStyle(
                    fontSize: 11,
                    color: (isToday && _isDayOff) ? _cBlue : AppColors.textHint,
                    fontWeight: (isToday && _isDayOff) ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                if (isToday && _isDayOff) ...[
                  const SizedBox(height: 4),
                  const Text('Selamat beristirahat!', style: TextStyle(fontSize: 9, color: AppColors.textHint)),
                ],
                if (isToday && _apiMessage != null && !_isDayOff) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      _apiMessage!,
                      style: TextStyle(fontSize: 9, color: AppColors.textHint.withValues(alpha: 0.7)),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final List<String> summaryParts = [];
    if (records.isNotEmpty) summaryParts.add('${records.length} Shift');
    if (dayPermits.isNotEmpty) summaryParts.add('${dayPermits.length} Ijin/Lembur');
    if (dayLeaves.isNotEmpty) summaryParts.add('${dayLeaves.length} Cuti');
    final summaryStr = summaryParts.join(' • ');

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  const Icon(Icons.schedule_rounded, size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      dateDisplay,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (summaryStr.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        summaryStr,
                        style: const TextStyle(fontSize: 9, color: AppColors.primary, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),

            if (rejectedSelfies > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildSectionHeader(
                  '$rejectedSelfies percobaan selfie ditolak Garda',
                  Icons.face_retouching_off_rounded,
                  _cRed,
                ),
              ),

            // 1. Shift Records
            if (records.isNotEmpty) ...[
              if (dayPermits.isNotEmpty || dayLeaves.isNotEmpty)
                _buildSectionHeader('Shift & Kehadiran', Icons.access_time_filled_rounded, AppColors.primary),
              for (int i = 0; i < records.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _buildShiftCard(records[i], isToday),
              ],
            ],

            // 2. Ijin / Sakit / Lembur / Dinas
            if (dayPermits.isNotEmpty) ...[
              if (records.isNotEmpty) const SizedBox(height: 16),
              _buildSectionHeader('Ijin, Sakit & Lembur', Icons.assignment_rounded, _cBlue),
              for (int i = 0; i < dayPermits.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _buildPermitCard(dayPermits[i]),
              ],
            ],

            // 3. Cuti
            if (dayLeaves.isNotEmpty) ...[
              if (records.isNotEmpty || dayPermits.isNotEmpty) const SizedBox(height: 16),
              _buildSectionHeader('Cuti Karyawan', Icons.beach_access_rounded, const Color(0xFF8B5CF6)),
              for (int i = 0; i < dayLeaves.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _buildLeaveCard(dayLeaves[i]),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Row(
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            title,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildPermitCard(Map<String, dynamic> permit) {
    final type = (permit['permission_type'] ?? permit['type'] ?? 'Ijin').toString();
    final status = (permit['status'] ?? 'pending').toString().toLowerCase();
    final reason = (permit['reason'] ?? permit['alasan'] ?? '-').toString();
    final startTime = permit['start_time']?.toString() ?? '';
    final endTime = permit['end_time']?.toString() ?? '';
    final hasTime = startTime.isNotEmpty || endTime.isNotEmpty;
    final timeStr = startTime.isNotEmpty && endTime.isNotEmpty
        ? '$startTime – $endTime'
        : (startTime.isNotEmpty ? startTime : endTime);

    Color statusColor;
    String statusText;
    IconData statusIcon;
    if (status == 'approved' || status == 'disetujui') {
      statusColor = _cGreen;
      statusText = 'Disetujui';
      statusIcon = Icons.check_circle_rounded;
    } else if (status == 'rejected' || status == 'ditolak') {
      statusColor = _cRed;
      statusText = 'Ditolak';
      statusIcon = Icons.cancel_rounded;
    } else {
      statusColor = _cYellow;
      statusText = 'Menunggu';
      statusIcon = Icons.hourglass_top_rounded;
    }

    Color typeColor = _cBlue;
    IconData typeIcon = Icons.description_rounded;
    final typeLower = type.toLowerCase();
    if (typeLower.contains('lembur')) {
      typeColor = const Color(0xFFF97316);
      typeIcon = Icons.access_alarm_rounded;
    } else if (typeLower.contains('dinas')) {
      typeColor = const Color(0xFF3B82F6);
      typeIcon = Icons.business_center_rounded;
    } else if (typeLower.contains('sakit')) {
      typeColor = const Color(0xFFEF4444);
      typeIcon = Icons.healing_rounded;
    }

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 3)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showPermitDetailSheet(permit),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.06),
                  border: Border(bottom: BorderSide(color: typeColor.withValues(alpha: 0.12))),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: typeColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(typeIcon, color: Colors.white, size: 10),
                          const SizedBox(width: 4),
                          Text(
                            type.toUpperCase(),
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 10, color: statusColor),
                          const SizedBox(width: 3),
                          Text(statusText, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: statusColor)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            reason,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasTime) ...[
                          const SizedBox(width: 8),
                          _infoChip(Icons.schedule_rounded, timeStr, typeColor),
                        ],
                      ],
                    ),
                    if (permit['notes'] != null && permit['notes'].toString().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        permit['notes'].toString(),
                        style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeaveCard(Map<String, dynamic> leave) {
    final type = (leave['leave_type'] ?? leave['tipe'] ?? 'Cuti').toString();
    final status = (leave['status'] ?? 'pending').toString().toLowerCase();
    final reason = (leave['reason'] ?? leave['alasan'] ?? '-').toString();
    final startDate = (leave['start_date']?.toString() ?? '').split('T').first;
    final endDate = (leave['end_date']?.toString() ?? startDate).split('T').first;
    final dateRange = startDate == endDate ? startDate : '$startDate s/d $endDate';

    Color statusColor;
    String statusText;
    IconData statusIcon;
    if (status == 'approved' || status == 'disetujui') {
      statusColor = _cGreen;
      statusText = 'Disetujui';
      statusIcon = Icons.check_circle_rounded;
    } else if (status == 'rejected' || status == 'ditolak') {
      statusColor = _cRed;
      statusText = 'Ditolak';
      statusIcon = Icons.cancel_rounded;
    } else {
      statusColor = _cYellow;
      statusText = 'Menunggu';
      statusIcon = Icons.hourglass_top_rounded;
    }

    const purpleColor = Color(0xFF8B5CF6);

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 3)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showLeaveDetailSheet(leave),
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: purpleColor.withValues(alpha: 0.06),
                  border: Border(bottom: BorderSide(color: purpleColor.withValues(alpha: 0.12))),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: purpleColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.beach_access_rounded, color: Colors.white, size: 10),
                          const SizedBox(width: 4),
                          Text(
                            type.toUpperCase(),
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 10, color: statusColor),
                          const SizedBox(width: 3),
                          Text(statusText, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: statusColor)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            reason,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (dateRange.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          _infoChip(Icons.calendar_today_rounded, dateRange, purpleColor),
                        ],
                      ],
                    ),
                    if (leave['notes'] != null && leave['notes'].toString().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        leave['notes'].toString(),
                        style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPermitDetailSheet(Map<String, dynamic> item) {
    final type = (item['permission_type'] ?? item['type'] ?? 'Ijin').toString();
    final date = (item['date'] ?? item['start_date'] ?? '-').toString().split('T').first;
    final reason = (item['reason'] ?? item['alasan'] ?? '-').toString();
    final notes = item['notes']?.toString();
    final status = (item['status'] ?? 'pending').toString().toLowerCase();
    final startTime = item['start_time']?.toString();
    final endTime = item['end_time']?.toString();
    final rejectionReason = item['rejection_reason']?.toString() ?? item['rejected_reason']?.toString();

    final timeStr = (startTime != null && startTime.isNotEmpty && endTime != null && endTime.isNotEmpty)
        ? '$startTime - $endTime'
        : (startTime != null && startTime.isNotEmpty ? startTime : '-');

    Color statusColor;
    String statusLabel;
    if (status == 'approved' || status == 'disetujui') {
      statusColor = _cGreen;
      statusLabel = 'Disetujui';
    } else if (status == 'rejected' || status == 'ditolak') {
      statusColor = _cRed;
      statusLabel = 'Ditolak';
    } else {
      statusColor = _cYellow;
      statusLabel = 'Menunggu';
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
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
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDBEAFE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.assignment_rounded, color: Color(0xFF3B82F6), size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Detail Riwayat Pengajuan',
                          style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: statusColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildDetailRow('Tanggal', date, icon: Icons.calendar_today_rounded),
                      if (timeStr != '-')
                        _buildDetailRow('Waktu', timeStr, icon: Icons.access_time_rounded),
                      _buildDetailRow('Status', statusLabel, icon: Icons.info_outline_rounded, valueColor: statusColor),
                      _buildDetailRow('Alasan', reason, icon: Icons.notes_rounded),
                      if (notes != null && notes.isNotEmpty)
                        _buildDetailRow('Catatan Tambahan', notes, icon: Icons.edit_note_rounded),
                      if (rejectionReason != null && rejectionReason.isNotEmpty)
                        _buildDetailRow('Alasan Penolakan', rejectionReason, icon: Icons.cancel_outlined, valueColor: const Color(0xFFEF4444)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLeaveDetailSheet(Map<String, dynamic> item) {
    final type = (item['leave_type'] ?? item['tipe'] ?? 'Cuti').toString();
    final startDate = (item['start_date']?.toString() ?? '-').split('T').first;
    final endDate = (item['end_date']?.toString() ?? startDate).split('T').first;
    final dateRange = startDate == endDate ? startDate : '$startDate s/d $endDate';
    final reason = (item['reason'] ?? item['alasan'] ?? '-').toString();
    final notes = item['notes']?.toString();
    final status = (item['status'] ?? 'pending').toString().toLowerCase();
    final rejectionReason = item['rejection_reason']?.toString() ?? item['rejected_reason']?.toString();

    Color statusColor;
    String statusLabel;
    if (status == 'approved' || status == 'disetujui') {
      statusColor = _cGreen;
      statusLabel = 'Disetujui';
    } else if (status == 'rejected' || status == 'ditolak') {
      statusColor = _cRed;
      statusLabel = 'Ditolak';
    } else {
      statusColor = _cYellow;
      statusLabel = 'Menunggu';
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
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
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3E8FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.beach_access_rounded, color: Color(0xFF8B5CF6), size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Detail Riwayat Cuti',
                          style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: statusColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildDetailRow('Rentang Tanggal', dateRange, icon: Icons.calendar_today_rounded),
                      _buildDetailRow('Status', statusLabel, icon: Icons.info_outline_rounded, valueColor: statusColor),
                      _buildDetailRow('Alasan Cuti', reason, icon: Icons.notes_rounded),
                      if (notes != null && notes.isNotEmpty)
                        _buildDetailRow('Catatan Tambahan', notes, icon: Icons.edit_note_rounded),
                      if (rejectionReason != null && rejectionReason.isNotEmpty)
                        _buildDetailRow('Alasan Penolakan', rejectionReason, icon: Icons.cancel_outlined, valueColor: const Color(0xFFEF4444)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {IconData? icon, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: AppColors.textHint),
            const SizedBox(width: 6),
          ],
          SizedBox(
            width: 110,
            child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textHint)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: valueColor ?? AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShiftCard(Map<String, dynamic> record, bool isToday) {
    final shiftRaw = record['shift'];
    final shift = shiftRaw is Map
        ? Map<String, dynamic>.from(shiftRaw)
        : <String, dynamic>{};
    final shiftName = (shift['name'] ?? record['shift_name'] ?? record['name'] ?? '').toString().trim();
    final shiftCode = (shift['code'] ?? record['shift_code'] ?? record['code'] ?? '').toString().trim();
    final startTime = (shift['start_time'] ?? record['start_time'] ?? '').toString().trim();
    final endTime = (shift['end_time'] ?? record['end_time'] ?? '').toString().trim();
    final clockIn = (record['clock_in'] ?? record['in_time'] ?? record['check_in'])?.toString();
    final clockOut = (record['clock_out'] ?? record['out_time'] ?? record['check_out'])?.toString();
    final isClockedIn = record['is_clocked_in'] == 1 || record['is_clocked_in'] == true || (clockIn != null && clockIn.isNotEmpty && clockIn != '-' && clockIn != '--:--');
    final isClockedOut = record['is_clocked_out'] == 1 || record['is_clocked_out'] == true || (clockOut != null && clockOut.isNotEmpty && clockOut != '-' && clockOut != '--:--');
    final status = record['status'] as String? ?? 'pending';
    final isLate = record['is_late'] == 1 || record['is_late'] == true;
    final isEarlyOut = record['is_early_out'] == 1 || record['is_early_out'] == true || record['is_early'] == 1 || record['is_early'] == true;
    final lateMinutes = _asInt(record['late_minutes']);
    final earlyOutMinutes = _asInt(record['early_out_minutes']);
    final workMinutes = _asInt(record['work_minutes'] ?? record['work_duration_minutes']);
    final clockInAddr = record['clock_in_address'] as String?;
    final clockOutAddr = record['clock_out_address'] as String?;
    final breakStart = (shift['break_start'] ?? record['break_start'] ?? '').toString().trim();
    final breakEnd = (shift['break_end'] ?? record['break_end'] ?? '').toString().trim();
    final hasBreak = breakStart.isNotEmpty && breakEnd.isNotEmpty;

    final badgeText = shiftCode.isNotEmpty ? shiftCode : (shiftName.isNotEmpty ? shiftName : 'Shift');
    final titleText = shiftName.isNotEmpty ? shiftName : (shiftCode.isNotEmpty ? 'Shift $shiftCode' : 'Shift Kerja');

    // ── Status Label ──────────────────────────────────────────
    Color statusColor;
    String statusText;
    IconData statusIcon;
    if (isClockedOut) {
      statusColor = _cGreen;
      statusText = 'Selesai';
      statusIcon = Icons.check_circle_rounded;
    } else if (isClockedIn) {
      statusColor = _cBlue;
      statusText = 'Sedang Bekerja';
      statusIcon = Icons.work_rounded;
    } else if (status == 'absent') {
      statusColor = _cRed;
      statusText = 'Alpha';
      statusIcon = Icons.cancel_rounded;
    } else {
      statusColor = _cGray;
      statusText = 'Pending';
      statusIcon = Icons.radio_button_unchecked_rounded;
    }

    // ── Work Duration ─────────────────────────────────────────
    String workDurationStr = '-';
    if (workMinutes > 0) {
      final h = workMinutes ~/ 60;
      final m = workMinutes % 60;
      workDurationStr = h > 0 ? '${h}j ${m}m' : '${m}m';
    } else if (isClockedIn && clockIn != null && clockOut != null) {
      try {
        final inDt = DateTime.tryParse(clockIn);
        final outDt = DateTime.tryParse(clockOut);
        if (inDt != null && outDt != null) {
          final diff = outDt.difference(inDt).inMinutes;
          final h = diff ~/ 60;
          final m = diff % 60;
          workDurationStr = h > 0 ? '${h}j ${m}m' : '${m}m';
        }
      } catch (_) {}
    }

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Card Header ──────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.05),
              border: Border(bottom: BorderSide(color: statusColor.withValues(alpha: 0.12))),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    titleText,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Status badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 11, color: statusColor),
                      const SizedBox(width: 3),
                      Text(statusText, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: statusColor)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Actual Check-In / Check-Out Row ──────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(
              children: [
                // Check-In actual
                Expanded(
                  child: _clockBlock(
                    icon: Icons.login_rounded,
                    label: 'Check-In',
                    time: isClockedIn ? _formatClockTime(clockIn) : '--:--',
                    address: clockInAddr,
                    color: _cGreen,
                    active: isClockedIn,
                  ),
                ),
                Container(
                  width: 1,
                  height: 50,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: const Color(0xFFE5E7EB),
                ),
                // Check-Out actual
                Expanded(
                  child: _clockBlock(
                    icon: Icons.logout_rounded,
                    label: 'Check-Out',
                    time: isClockedOut ? _formatClockTime(clockOut) : '--:--',
                    address: clockOutAddr,
                    color: _cRed,
                    active: isClockedOut,
                  ),
                ),
              ],
            ),
          ),

          // ── Info Chips: Jam Kerja, Durasi Kerja, Telat, Pulang Cepat, Istirahat ──
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                // Jam kerja shift
                if (startTime.isNotEmpty && endTime.isNotEmpty)
                  _infoChip(Icons.schedule_rounded, '$startTime – $endTime', const Color(0xFF475569)),
                // Durasi kerja
                if (isClockedIn && workDurationStr != '-')
                  _infoChip(Icons.timer_rounded, 'Kerja: $workDurationStr', const Color(0xFF3B82F6)),
                // Terlambat
                if (isLate)
                  _infoChip(
                    Icons.warning_amber_rounded,
                    lateMinutes > 0 ? 'Terlambat ${lateMinutes}m' : 'Terlambat',
                    _cYellow,
                  ),
                // Pulang cepat
                if (isEarlyOut)
                  _infoChip(
                    Icons.exit_to_app_rounded,
                    earlyOutMinutes > 0 ? 'Pulang cepat ${earlyOutMinutes}m' : 'Pulang cepat',
                    const Color(0xFFA855F7),
                  ),
                // Istirahat jadwal
                if (hasBreak)
                  _infoChip(Icons.coffee_rounded, 'Istirahat: ${_formatClockTime(breakStart)} – ${_formatClockTime(breakEnd)}', _cGray),
              ],
            ),
          ),
          if (isToday) ...[
            if (!isClockedIn && _isInClockInWindow(record)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _doClockIn(record),
                    icon: const Icon(Icons.login_rounded, size: 16),
                    label: const Text('Check-In Sekarang', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _cGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),
            ] else if (isClockedIn && !isClockedOut && _isInClockOutWindow(record)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _doClockOut(record),
                    icon: const Icon(Icons.logout_rounded, size: 16),
                    label: const Text('Check-Out Sekarang', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _cRed,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ── Helper sub-widgets ────────────────────────────────────────────

  Widget _clockBlock({
    required IconData icon,
    required String label,
    required String time,
    required Color color,
    required bool active,
    String? address,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 11, color: active ? color : _cGray),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: active ? color.withValues(alpha: 0.8) : _cGray,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          time,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: active ? color : _cGray,
            height: 1,
          ),
        ),
        if (address != null && address.isNotEmpty) ...[
          const SizedBox(height: 3),
          Row(
            children: [
              Icon(Icons.location_on_rounded, size: 9, color: _cGray),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  address,
                  style: const TextStyle(fontSize: 8.5, color: AppColors.textHint, height: 1.2),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ] else if (!active) ...[
          const SizedBox(height: 3),
          Text('-', style: TextStyle(fontSize: 9, color: _cGray.withValues(alpha: 0.5))),
        ],
      ],
    );
  }

  Widget _infoChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

