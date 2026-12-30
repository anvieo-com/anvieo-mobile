import 'dart:convert';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/app_colors.dart';
import '../../core/database/user_database.dart';
import '../../core/database/attendance_database.dart';
import '../../core/services/attendance_service.dart';
import '../../core/services/branch_service.dart';
import '../../core/services/pengajuan_service.dart';
import '../../core/services/announcement_service.dart';
import '../../core/services/approval_service.dart';
import '../../core/routes/app_routes.dart';
import '../absen/pages/titik_absen_page.dart';
import '../absen/pages/checkin_map_page.dart';
import '../absen/pages/checkin_selfie_page.dart';
import '../absen/models/attendance_shift_model.dart';
import '../absen/widgets/attendance_shift_card.dart';
import '../approval/approval_page.dart';
import '../inbox/inbox_page.dart';
import '../pengajuan/ijin_list_page.dart';
import '../pengajuan/cuti_list_page.dart';
import '../dashboard/dashboard_page.dart';
import 'all_menus_page.dart';
import 'widgets/branch_picker_sheet.dart';

enum ToastType { success, warning, danger }

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with RouteAware {
  String _userName = '';
  String _userNik = '';
  String _userLocation = '';
  String _userUnitBisnis = 'ANVIEO Enterprise';
  BranchAccess _access = const BranchAccess();
  Uint8List? _avatarBytes;

  List<AttendanceShiftModel> _todayShifts = []; // shift yang tampil di kotak biru (hanya yang sudah absen)
  bool _isShiftReady = false;
  bool _isDayOff = false;
  bool _noAttendanceToday = false;
  final int _unreadNotificationCount = 2;
  List<Map<String, dynamic>> _permitsList = [];
  List<Map<String, dynamic>> _announcementsApiList = [];
  bool _isLoadingAnnouncements = false;
  int _pendingApprovals = 0;

  @override
  void initState() {
    super.initState();
    branchService.access.addListener(_onAccessChanged);
    _bootstrap();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) {
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    branchService.access.removeListener(_onAccessChanged);
    super.dispose();
  }

  /// Role atau fiturnya baru diperbarui dari server, mungkin dari halaman lain.
  void _onAccessChanged() {
    if (mounted) setState(() => _access = branchService.access.value);
  }

  /// Sebuah route di atas Home (mis. Riwayat Absensi, Ijin, Cuti) baru ditutup.
  /// Ambil ULANG data absensi hari ini dari API lalu simpan ke SQLite dan
  /// perbarui kotak biru, agar selalu konsisten dengan kondisi terbaru.
  @override
  void didPopNext() {
    super.didPopNext();
    _syncFromApi();
    _loadPendingApprovals();
  }

  Future<void> _bootstrap() async {
    await _loadUserData();
    await Future.wait([
      _syncFromApi(),
      _loadPermitsAndAnnouncements(),
      _loadPendingApprovals(),
    ]);
  }

  /// Jumlah pengajuan yang menunggu keputusan, untuk angka di menu Persetujuan.
  Future<void> _loadPendingApprovals() async {
    if (!_access.can(AppFeature.approval)) return;
    final res = await approvalService.list();
    if (mounted && res.success) setState(() => _pendingApprovals = res.data!.length);
  }

  /// Kotak biru membaca dari SQLite (cache hasil sinkronisasi API) sebagai
  /// fallback / render cepat. Service `getTodayAttendance` selalu menulis ulang
  /// record hari ini ke SQLite, sehingga cache ini selalu sama dengan hasil API.
  /// Guard di SQLite memastikan hanya data tanggal hari ini yang dibaca.
  Future<void> _initShiftData() async {
    try {
      final rows = await AttendanceDatabase.getTodayAllShifts();
      final isDayOffMeta = await AttendanceDatabase.getMeta('is_day_off');
      if (!mounted) return;
      _applyTodayShifts(rows, isDayOffMeta == 'true', source: 'SQLite');
    } catch (_) {
      if (!mounted) return;
      _applyTodayShifts(<dynamic>[], false, source: 'SQLite(error)');
    }
  }

  /// Ambil data absensi HARI INI dari API, lalu bangun kotak biru langsung dari
  /// hasil API (bukan dari cache SQLite yang bisa basi). Service menyimpan
  /// snapshot hasil API ke SQLite untuk halaman Riwayat & fallback offline.
  Future<void> _syncFromApi() async {
    if (!_access.can(AppFeature.attendance)) return;
    try {
      final res = await attendanceService.getTodayAttendance();
      debugPrint('[HOME] syncFromApi response: success=${res.success}, message=${res.message}');

      if (res.success) {
        if (res.data is Map<String, dynamic>) {
          final data = res.data as Map<String, dynamic>;
          final rawShifts = data['shifts_today'];
          final List<dynamic> shiftsToday = rawShifts is List ? rawShifts : [];
          final isDayOff = data['is_day_off'] == true;
          _applyTodayShifts(shiftsToday, isDayOff, source: 'API');
        } else {
          // Response sukses tanpa payload tidak boleh menghidupkan kembali
          // cache lama sebagai kotak biru.
          _applyTodayShifts(<dynamic>[], false, source: 'API(empty)');
        }
        return;
      }
    } catch (e) {
      debugPrint('[HOME] Error sync today attendance: $e');
    }

    // API gagal → fallback ke cache SQLite lokal.
    // (getTodayAllShifts sudah difilter hanya untuk tanggal hari ini.)
    if (mounted) await _initShiftData();
  }

  /// Terapkan daftar shift hari ini ke state dengan urutan prioritas:
  ///  1. CEK ABSEN DULU — apakah tabel attendance hari ini ada record absen?
  ///  2. Jika ADA absen  → baru tampilkan shift (kotak biru) beserta datanya.
  ///  3. Jika TIDAK ada absen → kotak biru HILANG; kartu putih/grey yang
  ///     tampil (walaupun shift tetap terjadwal), sesuai spesifikasi:
  ///     "cek apakah di tabel attendance ada absen hari ini, jika ada baru cek shift".
  void _applyTodayShifts(List<dynamic> shiftsToday, bool isDayOff, {required String source}) {
    if (!mounted) return;
    final models = shiftsToday
        .whereType<Map>()
        .map((s) => _mapDbRowToShiftModel(Map<dynamic, dynamic>.from(s)))
        .toList();

    // 1. Cek dulu: apakah ada absen hari ini di tabel attendance?
    final hasAttendanceToday = models.any(_hasAttendanceRecord);

    setState(() {
      _isDayOff = isDayOff;
      // Kotak biru hanya diisi shift jika ada absen hari ini; jika belum ada
      // absen sama sekali, kotak biru hilang (kartu putih yang tampil).
      _todayShifts = isDayOff || !hasAttendanceToday ? <AttendanceShiftModel>[] : models;
      _noAttendanceToday = !_isDayOff && _todayShifts.isEmpty;
      _isShiftReady = true;
    });
    debugPrint('[HOME] kotak biru dari $source: ${_todayShifts.length}/${models.length} shift '
        '(ada absen=$hasAttendanceToday, is_day_off=$isDayOff)');
  }

  /// True jika shift ini punya record absensi nyata HARI INI di tabel
  /// attendance: ada uuid attendance dari server (bukan placeholder
  /// `sched-*` dari cache) atau minimal sudah clock-in/out.
  bool _hasAttendanceRecord(AttendanceShiftModel shift) {
    final id = shift.uuidAtt?.trim();
    final hasRealId = id != null && id.isNotEmpty && !id.startsWith('sched-');
    if (hasRealId) return true;
    if (shift.isCheckedIn || shift.isCheckedOut) return true;
    return false;
  }

  Future<void> _loadPermitsAndAnnouncements() async {
    try {
      final List<Map<String, dynamic>> permits = [];

      final ijinRes = _access.can(AppFeature.permit) ? await pengajuanService.getListIjin(perPage: 5) : null;
      if (ijinRes != null && ijinRes.success && ijinRes.data != null) {
        final rawList = ijinRes.data is List
            ? ijinRes.data as List
            : (ijinRes.data['items'] ?? ijinRes.data['data'] ?? []) as List;
        for (final item in rawList) {
          if (item is Map) {
            final type = item['permission_type']?.toString() ?? 'Ijin';
            final desc = item['reason']?.toString() ?? '-';
            final status = (item['status']?.toString() ?? 'pending').toLowerCase();
            final isApproved = status == 'approved' ? true : (status == 'rejected' ? false : null);
            final statusLabel = status == 'approved' ? 'Disetujui' : (status == 'rejected' ? 'Ditolak' : 'Menunggu');

            final rawDate = item['date']?.toString() ?? item['created_at']?.toString() ?? '';
            final dt = DateTime.tryParse(rawDate) ?? DateTime.now();
            final weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
            final months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
            final day = weekdays[dt.weekday - 1];
            final dateStr = dt.day.toString();
            final monthStr = months[dt.month - 1];

            permits.add({
              'id': item['id']?.toString() ?? '',
              'type': type,
              'category': 'ijin',
              'desc': desc,
              'status': statusLabel,
              'status_raw': status,
              'day': day,
              'date': dateStr,
              'month': monthStr,
              'approved': isApproved,
              'raw_date': rawDate,
              'item_data': item,
            });
          }
        }
      }

      final cutiRes = _access.can(AppFeature.leave) ? await pengajuanService.getListCuti(perPage: 5) : null;
      if (cutiRes != null && cutiRes.success && cutiRes.data != null) {
        final rawList = cutiRes.data is List
            ? cutiRes.data as List
            : (cutiRes.data['items'] ?? cutiRes.data['data'] ?? []) as List;
        for (final item in rawList) {
          if (item is Map) {
            final type = 'Cuti ${item['leave_type']?.toString() ?? ''}'.trim();
            final desc = item['reason']?.toString() ?? '-';
            final status = (item['status']?.toString() ?? 'pending').toLowerCase();
            final isApproved = status == 'approved' ? true : (status == 'rejected' ? false : null);
            final statusLabel = status == 'approved' ? 'Disetujui' : (status == 'rejected' ? 'Ditolak' : 'Menunggu');

            final rawDate = item['start_date']?.toString() ?? item['created_at']?.toString() ?? '';
            final dt = DateTime.tryParse(rawDate) ?? DateTime.now();
            final weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
            final months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
            final day = weekdays[dt.weekday - 1];
            final dateStr = dt.day.toString();
            final monthStr = months[dt.month - 1];

            permits.add({
              'id': item['id']?.toString() ?? '',
              'type': type,
              'category': 'cuti',
              'desc': desc,
              'status': statusLabel,
              'status_raw': status,
              'day': day,
              'date': dateStr,
              'month': monthStr,
              'approved': isApproved,
              'raw_date': rawDate,
              'item_data': item,
            });
          }
        }
      }

      permits.sort((a, b) => (b['raw_date']?.toString() ?? '').compareTo(a['raw_date']?.toString() ?? ''));

      if (mounted) {
        setState(() {
          _permitsList = permits;
        });
      }
    } catch (_) {}

    // Load pengumuman dari API
    if (!_access.can(AppFeature.announcements)) return;
    try {
      if (mounted) setState(() => _isLoadingAnnouncements = true);
      final annRes = await announcementService.getAnnouncements(limit: 10);
      debugPrint('[HOME] annRes.success=${annRes.success}, code=${annRes.code}, msg=${annRes.message}');
      debugPrint('[HOME] annRes.data=${annRes.data}');
      if (mounted) {
        final List<Map<String, dynamic>> annList = [];
        if (annRes.success && annRes.data != null) {
          List rawItems = [];
          if (annRes.data is List) {
            rawItems = annRes.data as List;
          } else if (annRes.data is Map) {
            final d = annRes.data as Map;
            rawItems = (d['items'] ?? d['data'] ?? []) as List;
          }
          debugPrint('[HOME] rawItems count=${rawItems.length}');
          for (final item in rawItems) {
            if (item is Map) {
              final title = item['title']?.toString() ?? '';
              final body = (item['body'] ?? item['content'])?.toString() ?? '';
              final time = item['time_ago']?.toString() ?? item['time']?.toString() ?? '';
              final icon = item['icon']?.toString() ?? item['icon_name']?.toString() ?? 'campaign';
              annList.add({
                'title': title,
                'body': body,
                'time': time,
                'icon_name': icon,
                'is_pinned': item['is_pinned'] == true,
                'author': item['author_name']?.toString() ?? '',
              });
            }
          }
        }
        debugPrint('[HOME] annList count=${annList.length}');
        setState(() {
          _announcementsApiList = annList;
          _isLoadingAnnouncements = false;
        });
      }
    } catch (e, st) {
      debugPrint('[HOME] ERROR load announcements: $e\n$st');
      if (mounted) setState(() => _isLoadingAnnouncements = false);
    }
  }

  String? _dbTime(dynamic v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

  AttendanceShiftModel _mapDbRowToShiftModel(Map<dynamic, dynamic> r) {
    // Baris SQLite bisa menyimpan snapshot API utuh di kolom `payload`
    // (JSON item shifts_today, termasuk objek shift bersarang). Decode
    // agar mapping memakai struktur yang sama dengan respons API.
    Map<dynamic, dynamic> row = r;
    final payload = r['payload'];
    if (payload is String && payload.isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map) row = Map<dynamic, dynamic>.from(decoded);
      } catch (_) {}
    }
    final shift = row['shift'] is Map ? row['shift'] as Map : row;
    return AttendanceShiftModel(
      idShift: shift['id'] ?? row['shift_id'] ?? row['id_shift'] ?? 1,
      shiftName: shift['name']?.toString() ?? row['shift_name']?.toString() ?? 'Shift Normal',
      checkInStart: _dbTime(shift['in_scan_start']) ??
          _dbTime(row['in_scan_start']) ??
          _dbTime(shift['start_time']) ??
          _dbTime(row['start_time']) ??
          '07:00',
      checkInFinish: _dbTime(shift['in_scan_end']) ??
          _dbTime(row['in_scan_end']) ??
          _dbTime(shift['end_time']) ??
          _dbTime(row['end_time']) ??
          '09:00',
      checkOutStart: _dbTime(shift['out_scan_start']) ??
          _dbTime(row['out_scan_start']) ??
          _dbTime(shift['end_time']) ??
          _dbTime(row['end_time']) ??
          '16:00',
      checkOutFinish: _dbTime(shift['out_scan_end']) ??
          _dbTime(row['out_scan_end']) ??
          _dbTime(shift['end_time']) ??
          _dbTime(row['end_time']) ??
          '19:00',
      breakStart: _dbTime(shift['break_start']) ?? _dbTime(row['break_start']) ?? '',
      breakFinish: _dbTime(shift['break_end']) ?? _dbTime(row['break_end']) ?? '',
      shiftStart: _dbTime(shift['start_time']) ?? _dbTime(row['start_time']) ?? '',
      shiftEnd: _dbTime(shift['end_time']) ?? _dbTime(row['end_time']) ?? '',
      employeeTimezone: row['employee_timezone']?.toString() ?? 'Asia/Jakarta',
      clockIn: _dbTime(row['clock_in']),
      clockOut: _dbTime(row['clock_out']),
      clockInAddress: row['clock_in_address']?.toString(),
      clockOutAddress: row['clock_out_address']?.toString(),
      uuidAtt: row['id']?.toString(),
      attendanceDate: _dbTime(row['attendance_date']),
      unitBisnis: _userUnitBisnis,
      breakRecord: row['break_record'] != null
          ? (row['break_record'] is ShiftBreakModel
              ? row['break_record'] as ShiftBreakModel
              : (row['break_record'] is String
                  ? ShiftBreakModel.fromJson(
                      Map<String, dynamic>.from(jsonDecode(row['break_record'] as String) as Map))
                  : ShiftBreakModel.fromJson(Map<String, dynamic>.from(row['break_record'] as Map))))
          : ((row['break_start_time'] != null || row['actual_break_start'] != null)
              ? ShiftBreakModel(
                  startTime: _dbTime(row['break_start_time'] ?? row['actual_break_start']),
                  endTime: _dbTime(row['break_end_time'] ?? row['actual_break_end']),
                )
              : null),
    );
  }

  /// Loader saat mengirim data absensi ke server (clock-in / clock-out).
  void _showSubmitLoader() {
    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppColors.primary),
                const SizedBox(height: 16),
                const Text(
                  'Mengirim data absensi...',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Mengirim data ke server, mohon tunggu.',
                  style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Check-In: buka halaman peta → user pilih titik gudang/workshop
  /// dalam radius 30 m → absen dengan koordinat GPS asli.
  Future<void> _handleCheckIn(AttendanceShiftModel shift) async {
    final result = await Navigator.push<CheckinLocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckinMapPage(shiftName: shift.shiftName),
      ),
    );
    if (!mounted || result == null) return;

    String? selfieImage;
    if (mounted) {
      selfieImage = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => CheckinSelfiePage(
            shiftName: shift.shiftName,
            locationName: result.name,
            workHours: shift.displayWorkHours.isNotEmpty ? shift.displayWorkHours : shift.displayCheckInWindow,
          ),
        ),
      );
    }
    if (!mounted || selfieImage == null) return;

    // Loader saat mengirim data absensi ke server.
    if (mounted) _showSubmitLoader();

    final res = await attendanceService.clockIn(
      lat: result.userLat,
      lng: result.userLng,
      address: result.name,
      gpsAccuracy: result.accuracyMeters,
      shiftId: shift.idShift is int ? shift.idShift as int : int.tryParse(shift.idShift.toString()),
      isFakeGps: result.isFakeGps,
      realLat: result.realLat,
      realLng: result.realLng,
      fakeAppPackage: result.fakeAppPackage,
      fakeAppName: result.fakeAppName,
      clockInImageId: selfieImage,
      branchId: result.branchId,
    );

    // Tutup loader
    if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    if (!mounted) return;

    if (res.success) {
      // ── Langsung update state lokal agar tombol Istirahat & badge hijau muncul seketika ──
      final resData = res.data;
      final clockInTimeFromApi = resData is Map<String, dynamic>
          ? resData['clock_in']?.toString()
          : null;
      final effectiveClockIn =
          clockInTimeFromApi?.isNotEmpty == true ? clockInTimeFromApi! : DateTime.now().toIso8601String();

      final idx = _todayShifts.indexWhere(
        (s) => s.idShift.toString() == shift.idShift.toString(),
      );
      if (idx != -1 && mounted) {
        setState(() {
          _todayShifts[idx] = _todayShifts[idx].copyWith(
            clockIn: effectiveClockIn,
            clockInAddress: result.name,
          );
        });
      }

      if (result.isFakeGps) {
        _showToast(
          message: 'Check-in tercatat, NAMUN dilaporkan sebagai kecurangan fake GPS!',
          type: ToastType.danger,
        );
      } else {
        _showToast(message: 'Berhasil Check-In di ${result.name}!', type: ToastType.success);
      }

      await _syncFromApi();
    } else {
      _showToast(message: res.message, type: ToastType.danger);
    }
  }

  /// Check-Out: buka halaman peta → user pilih titik gudang/workshop
  /// dalam radius 30 m → foto selfie smile recognize → kirim data check-out.
  Future<void> _handleCheckOut(AttendanceShiftModel shift) async {
    final result = await Navigator.push<CheckinLocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckinMapPage(shiftName: shift.shiftName),
      ),
    );
    if (!mounted || result == null) return;

    String? selfieImage;
    if (mounted) {
      selfieImage = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (_) => CheckinSelfiePage(
            shiftName: shift.shiftName,
            locationName: result.name,
            workHours: shift.displayWorkHours.isNotEmpty ? shift.displayWorkHours : shift.displayCheckInWindow,
          ),
        ),
      );
    }
    if (!mounted || selfieImage == null) return;

    // Loader saat mengirim data check-out ke server.
    if (mounted) _showSubmitLoader();

    final res = await attendanceService.clockOut(
      lat: result.userLat,
      lng: result.userLng,
      address: result.name,
      gpsAccuracy: result.accuracyMeters,
      shiftId: shift.idShift is int ? shift.idShift as int : int.tryParse(shift.idShift.toString()),
      isFakeGps: result.isFakeGps,
      realLat: result.realLat,
      realLng: result.realLng,
      fakeAppPackage: result.fakeAppPackage,
      fakeAppName: result.fakeAppName,
      clockOutImageId: selfieImage,
      branchId: result.branchId,
    );

    // Tutup loader
    if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
      Navigator.of(context, rootNavigator: true).pop();
    }
    if (!mounted) return;

    if (res.success) {
      // ── Langsung update state lokal agar badge merah jam check-out muncul seketika ──
      final resData = res.data;
      final clockOutTimeFromApi = resData is Map<String, dynamic>
          ? resData['clock_out']?.toString()
          : null;
      final effectiveClockOut =
          clockOutTimeFromApi?.isNotEmpty == true ? clockOutTimeFromApi! : DateTime.now().toIso8601String();

      final idx = _todayShifts.indexWhere(
        (s) => s.idShift.toString() == shift.idShift.toString(),
      );
      if (idx != -1 && mounted) {
        setState(() {
          _todayShifts[idx] = _todayShifts[idx].copyWith(
            clockOut: effectiveClockOut,
            clockOutAddress: result.name,
          );
        });
      }

      if (result.isFakeGps) {
        _showToast(
          message: 'Check-out tercatat, NAMUN dilaporkan sebagai kecurangan fake GPS!',
          type: ToastType.danger,
        );
      } else {
        _showToast(message: 'Berhasil Check-Out di ${result.name}!', type: ToastType.success);
      }
      await _syncFromApi();
    } else {
      _showToast(message: res.message, type: ToastType.danger);
    }
  }

  Future<void> _handleStartBreak(AttendanceShiftModel shift) async {
    // Dapatkan koordinat GPS saat ini
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
    } catch (_) {}

    final shiftId = shift.idShift is int
        ? shift.idShift as int
        : int.tryParse(shift.idShift.toString()) ?? 0;

    final res = await attendanceService.startBreak(
      shiftId: shiftId,
      lat: position?.latitude ?? 0.0,
      lng: position?.longitude ?? 0.0,
      gpsAccuracy: position?.accuracy,
    );

    if (!mounted) return;

    if (res.success) {
      // Ambil waktu break_start dari respons API, fallback ke waktu lokal
      final resData = res.data;
      final breakStartFromApi = resData is Map<String, dynamic>
          ? (resData['break_start']?.toString() ?? resData['break_start_time']?.toString())
          : null;
      final effectiveStart = (breakStartFromApi != null && breakStartFromApi.isNotEmpty)
          ? breakStartFromApi
          : DateTime.now().toIso8601String();

      final idx = _todayShifts.indexWhere(
        (s) => s.idShift.toString() == shift.idShift.toString(),
      );
      if (idx != -1 && mounted) {
        setState(() {
          _todayShifts[idx] = _todayShifts[idx].copyWith(
            breakRecord: ShiftBreakModel(startTime: effectiveStart),
          );
        });
      }
      _showToast(
        message: 'Istirahat dimulai. Selamat beristirahat!',
        type: ToastType.success,
      );
      await _syncFromApi();
    } else {
      _showToast(message: res.message, type: ToastType.danger);
    }
  }

  Future<void> _handleFinishBreak(AttendanceShiftModel shift) async {
    // Dapatkan koordinat GPS saat ini
    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
    } catch (_) {}

    final shiftId = shift.idShift is int
        ? shift.idShift as int
        : int.tryParse(shift.idShift.toString()) ?? 0;

    final res = await attendanceService.finishBreak(
      shiftId: shiftId,
      lat: position?.latitude ?? 0.0,
      lng: position?.longitude ?? 0.0,
      gpsAccuracy: position?.accuracy,
    );

    if (!mounted) return;

    if (res.success) {
      // Ambil waktu break_end dari respons API, fallback ke waktu lokal
      final resData = res.data;
      final breakEndFromApi = resData is Map<String, dynamic>
          ? (resData['break_end']?.toString() ?? resData['break_end_time']?.toString())
          : null;
      final effectiveEnd = (breakEndFromApi != null && breakEndFromApi.isNotEmpty)
          ? breakEndFromApi
          : DateTime.now().toIso8601String();

      final idx = _todayShifts.indexWhere(
        (s) => s.idShift.toString() == shift.idShift.toString(),
      );
      if (idx != -1 && mounted) {
        final currentBreak = _todayShifts[idx].breakRecord;
        setState(() {
          _todayShifts[idx] = _todayShifts[idx].copyWith(
            breakRecord: currentBreak != null
                ? currentBreak.copyWith(endTime: effectiveEnd)
                : ShiftBreakModel(
                    startTime: effectiveEnd,
                    endTime: effectiveEnd,
                  ),
          );
        });
      }
      _showToast(
        message: 'Istirahat selesai. Selamat kembali bekerja!',
        type: ToastType.success,
      );
      await _syncFromApi();
    } else {
      _showToast(message: res.message, type: ToastType.danger);
    }
  }

  void _showToast({required String message, required ToastType type}) {
    Color bg;
    IconData icon;

    switch (type) {
      case ToastType.success:
        bg = const Color(0xFF16A34A); // Hijau Sukses
        icon = Icons.check_circle_rounded;
        break;
      case ToastType.warning:
        bg = const Color(0xFFD97706); // Kuning Warning
        icon = Icons.warning_amber_rounded;
        break;
      case ToastType.danger:
        bg = const Color(0xFFDC2626); // Merah Danger
        icon = Icons.error_outline_rounded;
        break;
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _loadUserData() async {
    final user = await UserDatabase.getUser();
    final access = await branchService.load();
    if (user != null && mounted) {
      Uint8List? bytes;
      final avatarStr = user['avatar']?.toString();
      if (avatarStr != null && avatarStr.isNotEmpty) {
        try {
          String clean = avatarStr;
          if (clean.contains(',')) {
            clean = clean.split(',').last;
          }
          clean = clean.replaceAll(RegExp(r'\s+'), '');
          bytes = base64Decode(clean);
        } catch (_) {}
      }

      String location = '';
      String unit = 'ANVIEO Enterprise';
      if (user['gudang'] != null) {
        final g = user['gudang'] as Map<String, dynamic>;
        location = g['nama'] ?? '';
      } else if (user['cabang'] != null) {
        final c = user['cabang'] as Map<String, dynamic>;
        location = c['nama'] ?? '';
      }
      if (user['unit_bisnis'] != null) {
        final u = user['unit_bisnis'] as Map<String, dynamic>;
        unit = u['nama'] ?? 'ANVIEO Enterprise';
        if (location.isEmpty) location = unit;
      }
      setState(() {
        _avatarBytes = bytes;
        _userName = user['name'] ?? '';
        _userNik = user['emp_number'] ?? '';
        _userLocation = access.active?.nama ?? location;
        _access = access;
        _userUnitBisnis = unit;
      });
    }
  }

  /// Pindah wilayah, lalu muat ulang absensi: titik dan zona waktunya ikut berganti.
  Future<void> _pickBranch() async {
    final previousId = _access.activeId;
    final switched = await BranchPickerSheet.show(
      context,
      access: _access,
      hasOpenAttendance: _todayShifts.any((s) => s.isCheckedIn && !s.isCheckedOut),
    );
    if (!mounted) return;
    await _loadUserData();
    if (!mounted || _access.activeId == previousId) return;
    final active = switched?.active;
    if (active != null) {
      _showToast(
        message: active.canAttend
            ? 'Wilayah aktif: ${active.nama}'
            : 'Wilayah aktif: ${active.nama} (hanya melihat, absen tetap di lokasi utama)',
        type: ToastType.success,
      );
    }
    await _syncFromApi();
  }

  Future<void> _onRefreshAll() async {
    setState(() {
      _isShiftReady = false;
      _isDayOff = false;
      _noAttendanceToday = false;
    });
    await branchService.refresh();
    await _loadUserData(); // fitur role menentukan data mana yang dimuat
    await Future.wait([
      _syncFromApi(),
      _loadPermitsAndAnnouncements(),
      _loadPendingApprovals(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: _buildHeader(),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _onRefreshAll,
                color: AppColors.primary,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_access.can(AppFeature.attendance)) ...[
                        _buildAttendanceCard(),
                        const SizedBox(height: 14),
                      ],
                      _buildQuickMenu(),
                      const SizedBox(height: 16),
                      _buildPerizinanSection(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header ───────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25),
              width: 1.5,
            ),
          ),
          child: CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.border,
            backgroundImage: _avatarBytes != null ? MemoryImage(_avatarBytes!) : null,
            child: _avatarBytes == null
                ? const Icon(Icons.person_rounded, size: 26, color: AppColors.textHint)
                : null,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_userNik.isNotEmpty ? 'NIK: $_userNik' : '', style: const TextStyle(fontSize: 8, color: AppColors.textHint, letterSpacing: 0.3, height: 1.1)),
              const SizedBox(height: 2),
              Text(_userName.isNotEmpty ? _userName : '', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary, height: 1.2)),
              const SizedBox(height: 3),
              _buildLocation(),
            ],
          ),
        ),
        _buildNotificationButton(),
      ],
    );
  }

  /// Nama lokasi kerja; menjadi tombol bila karyawan punya lebih dari satu wilayah.
  Widget _buildLocation() {
    if (!_access.canSwitch) {
      return Text(_userLocation, style: const TextStyle(fontSize: 8, color: AppColors.textSecondary, height: 1.1));
    }
    return Semantics(
      button: true,
      label: 'Ganti wilayah',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _pickBranch,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on_rounded, size: 14, color: AppColors.accent),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  _userLocation.isNotEmpty ? _userLocation : 'Pilih wilayah',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.accent, height: 1.2),
                ),
              ),
              const Icon(Icons.expand_more_rounded, size: 16, color: AppColors.accent),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationButton() {
    final unreadCount = _unreadNotificationCount;
    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InboxPage())),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(
              Icons.notifications_none_rounded,
              size: 26,
              color: AppColors.textPrimary,
            ),
            if (unreadCount > 0)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 16,
                    minHeight: 16,
                  ),
                  child: Text(
                    '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Attendance Card ──────────────────────────────────────────────

  Widget _buildAttendanceCard() {
    if (!_isShiftReady) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
          ),
        ),
      );
    }
    return AttendanceShiftCard(
      shifts: _todayShifts,
      isReady: _isShiftReady,
      isDayOff: _isDayOff,
      noAttendanceToday: _noAttendanceToday,
      userNik: _userNik,
      userLocation: _userLocation,
      userUnitBisnis: _userUnitBisnis,
      onCheckIn: _handleCheckIn,
      onCheckOut: _handleCheckOut,
      onStartBreak: _handleStartBreak,
      onFinishBreak: _handleFinishBreak,
      onRefresh: _onRefreshAll,
    );
  }

  // ── Quick Menu ───────────────────────────────────────────────────

  static const _quickMenus = [
    {'icon': Icons.fact_check_rounded, 'label': 'Persetujuan', 'feature': AppFeature.approval, 'bg': Color(0xFFFFE4E6)},
    {'icon': Icons.assignment_rounded, 'label': 'Ijin', 'feature': AppFeature.permit, 'bg': Color(0xFFDBEAFE)},
    {'icon': Icons.card_travel_rounded, 'label': 'Dinas', 'feature': AppFeature.permit, 'bg': Color(0xFFE0E7FF)},
    {'icon': Icons.event_busy_rounded, 'label': 'Cuti', 'feature': AppFeature.leave, 'bg': Color(0xFFFEF3C7)},
    {'icon': Icons.place_rounded, 'label': 'Titik Absen', 'feature': AppFeature.attendance, 'bg': Color(0xFFEDE9FE)},
    {'icon': Icons.insights_rounded, 'label': 'My KPI', 'feature': AppFeature.kpi, 'bg': Color(0xFFD1FAE5)},
    {'icon': Icons.arrow_forward_rounded, 'label': 'Lainnya', 'bg': Color(0xFFF3F4F6)},
  ];

  Widget _buildQuickMenu() {
    final List<List<Map<String, dynamic>>> rows = [];
    final menus = _quickMenus.where((m) => m['feature'] == null || _access.can(m['feature'] as String)).toList();
    for (var i = 0; i < menus.length; i += 4) {
      rows.add(menus.sublist(i, (i + 4 < menus.length) ? i + 4 : menus.length));
    }

    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var c = 0; c < 4; c++) ...[
                if (c > 0) const SizedBox(width: 8),
                if (c < rows[r].length)
                  Expanded(child: _menuCard(rows[r][c]))
                else
                  const Expanded(child: SizedBox()),
              ],
            ],
          ),
        ],
      ],
    );
  }

  void _handleQuickMenuTap(String label) {
    if (label == 'Ijin') {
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
    } else if (label == 'Titik Absen') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TitikAbsenPage()));
    } else if (label == 'Persetujuan') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ApprovalPage()));
    } else if (label == 'My KPI') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const DashboardPage()));
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const AllMenusPage()));
    }
  }

  Widget _menuCard(Map<String, dynamic> item) {
    final label = item['label'] as String;
    final isLainnya = label == 'Lainnya';
    return GestureDetector(
      onTap: () => _handleQuickMenuTap(label),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 1))],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: item['bg'] as Color, borderRadius: BorderRadius.circular(8)),
              child: Badge(
                isLabelVisible: label == 'Persetujuan' && _pendingApprovals > 0,
                label: Text('$_pendingApprovals'),
                backgroundColor: AppColors.error,
                child: Icon(item['icon'] as IconData, color: isLainnya ? AppColors.textSecondary : AppColors.primary, size: 18),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: isLainnya ? AppColors.textSecondary : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _resolveAnnouncementIcon(String? name) {
    switch (name) {
      case 'celebration': return Icons.celebration_outlined;
      case 'warning': return Icons.warning_amber_rounded;
      case 'info': return Icons.info_outline_rounded;
      case 'work': return Icons.work_outline_rounded;
      case 'event': return Icons.event_note_outlined;
      case 'campaign':
      default: return Icons.campaign_rounded;
    }
  }

  Widget _buildPerizinanSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_access.can(AppFeature.leave) || _access.can(AppFeature.permit)) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Perizinan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
            ],
          ),
          const SizedBox(height: 10),
          if (_permitsList.isNotEmpty)
            SizedBox(
              height: 100,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _permitsList.length,
                separatorBuilder: (context, index) => const SizedBox(width: 10),
                itemBuilder: (context, i) => _permitSliderCard(_permitsList[i]),
              ),
            )
          else
            _buildEmptyBox(
              icon: Icons.assignment_late_outlined,
              message: 'Tidak ada data perizinan',
            ),
          const SizedBox(height: 18),
        ],
        if (_access.can(AppFeature.announcements)) ...[
          const Text('Pengumuman', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
          const SizedBox(height: 10),
          if (_isLoadingAnnouncements)
            const Center(child: Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ))
          else if (_announcementsApiList.isNotEmpty)
            ..._announcementsApiList.map((a) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _announcementCard(a),
            ))
          else
            _buildEmptyBox(
              icon: Icons.campaign_outlined,
              message: 'Tidak ada data pengumuman',
            ),
        ],
      ],
    );
  }

  Widget _buildEmptyBox({required IconData icon, required String message}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: const Color(0xFF94A3B8)),
          const SizedBox(width: 8),
          Text(
            message,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _permitSliderCard(Map<String, dynamic> p) {
    final bool? approved = p['approved'] as bool?;
    final Color statusColor = approved == true
        ? const Color(0xFF22C55E)
        : approved == false
            ? const Color(0xFFEF4444)
            : const Color(0xFFF59E0B);

    return GestureDetector(
      onTap: () => _showPermitDetail(p),
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(p['type'] as String, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(p['desc'] as String, style: const TextStyle(fontSize: 9, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                    child: Text(p['status'] as String, style: TextStyle(color: statusColor, fontSize: 8, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 42,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF1B2A4A), Color(0xFF2C3E6B)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Text(p['day'] as String, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 7, fontWeight: FontWeight.w500)),
                  Text(p['date'] as String, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700, height: 1.2)),
                  Text(p['month'] as String, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 7, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showPermitDetail(Map<String, dynamic> p) {
    final status = (p['status']?.toString() ?? 'Menunggu');
    final bool? approved = p['approved'] as bool?;
    final Color statusColor = approved == true
        ? const Color(0xFF22C55E)
        : approved == false
            ? const Color(0xFFEF4444)
            : const Color(0xFFF59E0B);
    final isIjin = (p['category'] ?? 'ijin') == 'ijin';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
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
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isIjin ? const Color(0xFFDBEAFE) : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isIjin ? Icons.assignment_rounded : Icons.event_busy_rounded,
                      color: isIjin ? const Color(0xFF3B82F6) : const Color(0xFFF59E0B),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p['type']?.toString() ?? 'Perizinan',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        Text(
                          '${p['day']}, ${p['date']} ${p['month']}',
                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
                      status,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: statusColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Keterangan / Alasan:', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textHint)),
                    const SizedBox(height: 4),
                    Text(
                      p['desc']?.toString() ?? '-',
                      style: const TextStyle(fontSize: 12, color: AppColors.textPrimary, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Tutup'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        if (isIjin) {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const IjinListPage()));
                        } else {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const CutiListPage()));
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Lihat Semua'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _announcementCard(Map<String, dynamic> a) {
    return GestureDetector(
      onTap: () => _showAnnouncementDetail(a),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.6)),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2))],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
              child: Icon(_resolveAnnouncementIcon(a['icon_name']?.toString()), size: 18, color: AppColors.accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          a['title'] as String,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(a['time']?.toString() ?? '', style: const TextStyle(fontSize: 9, color: AppColors.textHint)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    a['body'] as String,
                    style: const TextStyle(fontSize: 10, color: AppColors.textSecondary, height: 1.4),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAnnouncementDetail(Map<String, dynamic> a) {
    final title = a['title']?.toString() ?? 'Pengumuman';
    final body = a['body']?.toString() ?? '';
    final time = a['time']?.toString() ?? '';
    final author = a['author']?.toString() ?? '';
    final isPinned = a['is_pinned'] == true;
    final iconName = a['icon_name']?.toString();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(_resolveAnnouncementIcon(iconName), size: 24, color: AppColors.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isPinned) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            margin: const EdgeInsets.only(bottom: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('PINNED', style: TextStyle(fontSize: 8, fontWeight: FontWeight.w800, color: Color(0xFFEF4444))),
                          ),
                        ],
                        Text(
                          title,
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary, height: 1.3),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (author.isNotEmpty) ...[
                              Text(author, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                              if (time.isNotEmpty) const Text(' • ', style: TextStyle(fontSize: 10, color: AppColors.textHint)),
                            ],
                            if (time.isNotEmpty)
                              Text(time, style: const TextStyle(fontSize: 10, color: AppColors.textHint)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    body,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
                      height: 1.6,
                    ),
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
}
