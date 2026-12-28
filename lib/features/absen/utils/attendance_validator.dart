import 'dart:math';
import '../models/attendance_shift_model.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/face/database/face_database.dart';
import '../../../core/database/user_database.dart';

/// Hasil evaluasi validasi absensi
class AttendanceValidationResult {
  final bool isValid;
  final String? message;
  final String? code;

  const AttendanceValidationResult({
    required this.isValid,
    this.message,
    this.code,
  });

  factory AttendanceValidationResult.valid() => const AttendanceValidationResult(isValid: true);
  factory AttendanceValidationResult.invalid(String message, {String? code}) =>
      AttendanceValidationResult(isValid: false, message: message, code: code);
}

class AttendanceValidator {
  AttendanceValidator._();

  // ──────────────────────────────────────────────
  // 1. TIMEZONE CONVERSION
  // ──────────────────────────────────────────────

  /// Mengembalikan waktu sekarang yang sudah disesuaikan dengan zona waktu pegawai.
  /// Hanya field wall-clock (.hour/.minute/.second) yang bermakna — epoch-nya
  /// BUKAN epoch absolut yang valid, sehingga ini TIDAK boleh dipakai untuk
  /// aritmetika selisih (durasi). Untuk durasi, pakai DateTime.now() langsung
  /// bersama check-in yang sudah berupa epoch absolut (ISO 8601 dari server).
  static DateTime getNowInEmployeeTimezone(String? timezone) {
    final nowUtc = DateTime.now().toUtc();
    final tz = (timezone ?? 'Asia/Jakarta').trim();

    int offsetHours = 7;
    int offsetMinutes = 0;

    final lower = tz.toLowerCase();
    if (lower.contains('jayapura') || lower.contains('wit') || lower.contains('+9') || lower.contains('+09')) {
      offsetHours = 9;
    } else if (lower.contains('makassar') || lower.contains('wita') || lower.contains('bali') || lower.contains('+8') || lower.contains('+08')) {
      offsetHours = 8;
    } else if (lower.contains('jakarta') || lower.contains('wib') || lower.contains('+7') || lower.contains('+07')) {
      offsetHours = 7;
    } else if (tz.contains('+') || tz.contains('-')) {
      final match = RegExp(r'([+-])(\d{1,2}):?(\d{2})?').firstMatch(tz);
      if (match != null) {
        final sign = match.group(1) == '-' ? -1 : 1;
        final h = int.tryParse(match.group(2) ?? '7') ?? 7;
        final m = int.tryParse(match.group(3) ?? '0') ?? 0;
        offsetHours = sign * h;
        offsetMinutes = sign * m;
      }
    }

    // Hitung field wall-clock pegawai secara eksplisit (tangani rollover hari)
    // lalu bangun DateTime di zona lokal perangkat dengan field tersebut.
    int totalMinutes = nowUtc.hour * 60 + nowUtc.minute + offsetHours * 60 + offsetMinutes;
    while (totalMinutes < 0) {
      totalMinutes += 1440;
    }
    while (totalMinutes >= 1440) {
      totalMinutes -= 1440;
    }
    final empHour = totalMinutes ~/ 60;
    final empMinute = totalMinutes % 60;

    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, empHour, empMinute, nowUtc.second, nowUtc.millisecond, nowUtc.microsecond);
  }

  // ──────────────────────────────────────────────
  // 2. TIME WINDOW CHECK
  // ──────────────────────────────────────────────

  /// Memeriksa apakah waktu [nowInTz] berada di dalam jendela waktu [startStr] dan [finishStr] (inklusif).
  /// Format input: "HH:mm:ss" atau "HH:mm"
  static bool isInTimeWindow(DateTime nowInTz, String startStr, String finishStr) {
    final startMinutes = _parseToDayMinutes(startStr);
    final finishMinutes = _parseToDayMinutes(finishStr);

    if (startMinutes == null || finishMinutes == null) return false;

    final currentMinutes = nowInTz.hour * 60 + nowInTz.minute;

    if (finishMinutes >= startMinutes) {
      // Shift reguler pada hari yang sama (misal 07:00 s/d 09:00)
      return currentMinutes >= startMinutes && currentMinutes <= finishMinutes;
    } else {
      // Shift lintas tengah malam (misal 22:00 s/d 06:00)
      return currentMinutes >= startMinutes || currentMinutes <= finishMinutes;
    }
  }

  /// Memeriksa apakah waktu saat ini berada di dalam jendela Check-In shift.
  /// Jendela ketat mengikuti konfigurasi admin (scan-in start s/d scan-in
  /// end, mis. 07:00-13:00) — di luarnya tombol wajib disable. Shift lintas
  /// tengah malam didukung.
  static bool isInCheckInTimeWindow(AttendanceShiftModel shift, [DateTime? nowInTz]) {
    final now = nowInTz ?? getNowInEmployeeTimezone(shift.employeeTimezone);
    if (shift.checkInStart.isEmpty) return false;
    final finish = shift.effectiveCheckInFinish;
    if (finish.isEmpty) return false;
    return isInTimeWindow(now, shift.checkInStart, finish);
  }

  /// Memeriksa apakah waktu saat ini berada di dalam jendela Check-Out shift
  static bool isInCheckOutTimeWindow(AttendanceShiftModel shift, [DateTime? nowInTz]) {
    final now = nowInTz ?? getNowInEmployeeTimezone(shift.employeeTimezone);
    if (shift.checkOutStart.isEmpty || shift.checkOutFinish.isEmpty) return false;
    return isInTimeWindow(now, shift.checkOutStart, shift.checkOutFinish);
  }

  static int? _parseToDayMinutes(String timeStr) {
    try {
      final clean = timeStr.trim();
      final parts = clean.split(':');
      if (parts.length >= 2) {
        final h = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        return h * 60 + m;
      }
    } catch (_) {}
    return null;
  }

  // ──────────────────────────────────────────────
  // 3. MULTI-SHIFT SEQUENTIAL VALIDATION
  // ──────────────────────────────────────────────

  /// Memvalidasi apakah shift pada indeks [targetIndex] dapat di-check-in
  static AttendanceValidationResult canCheckInShift(
    List<AttendanceShiftModel> allShifts,
    int targetIndex, [
    DateTime? nowInTz,
  ]) {
    if (targetIndex < 0 || targetIndex >= allShifts.length) {
      return AttendanceValidationResult.invalid('Shift tidak ditemukan.');
    }

    final targetShift = allShifts[targetIndex];
    final now = nowInTz ?? getNowInEmployeeTimezone(targetShift.employeeTimezone);

    // 1. Cek apakah sudah check-in
    if (targetShift.isCheckedIn) {
      return AttendanceValidationResult.invalid('Anda sudah melakukan check-in pada shift ini.');
    }

    // 2. Validasi Sekuensial berbasis status & waktu.
    //
    //    Aturan lama mensyaratkan SEMUA shift sebelumnya sudah selesai
    //    (clock-in & clock-out). Konsekuensinya: karyawan yang lupa check-out
    //    shift sebelumnya TIDAK BISA check-in shift berikutnya walaupun
    //    jendela shift berikutnya sudah dibuka — padahal data shift lama
    //    harus tetap utuh sebagai bukti audit.
    //
    //    Aturan baru: shift sebelumnya hanya memblokir check-in shift
    //    berikutnya jika MASIH AKTIF — yaitu sudah di-check-in tapi belum
    //    di-check-out DAN jendela check-out shift tersebut belum lewat.
    //    Bila shift sebelumnya masih open tapi jendelanya sudah terlewat
    //    (karyawan lupa checkout), check-in shift berikutnya tetap
    //    diizinkan. Record shift sebelumnya tidak diubah/dihapus;
    //    admin/HR dapat menindaklajuti melalui laporan.
    for (int i = 0; i < targetIndex; i++) {
      final prevShift = allShifts[i];

      // Shift sebelumnya yang sudah selesai (clock-in + clock-out) → tidak memblokir.
      if (prevShift.isCompleted) continue;

      // Shift sebelumnya yang belum pernah di-check-in → tidak memblokir
      // (karyawan memang tidak menjalaninya).
      if (!prevShift.isCheckedIn) continue;

      // Shift sebelumnya sudah di-check-in tapi belum di-check-out.
      // Hanya blokir jika jendela check-out shift tersebut masih terbuka.
      if (_isPrevShiftStillActive(prevShift, now)) {
        return AttendanceValidationResult.invalid(
          'Shift ${prevShift.shiftName} masih aktif. '
          'Selesaikan check-out shift tersebut terlebih dahulu.',
          code: 'PREV_SHIFT_INCOMPLETE',
        );
      }
      // else: shift sebelumnya terlewat/abandoned (jendela checkout lewat).
      //       Lanjut perbolehkan check-in shift berikutnya.
    }

    // 3. Jendela Waktu Check-In
    if (!isInCheckInTimeWindow(targetShift, now)) {
      return AttendanceValidationResult.invalid(
        'Di luar jendela jam check-in (${targetShift.displayCheckInWindow}).',
        code: 'OUT_OF_WINDOW',
      );
    }

    return AttendanceValidationResult.valid();
  }

  /// True jika shift sebelumnya (yang sudah di-check-in tapi belum di-check-out)
  /// masih "aktif" menurut waktu saat ini. "Aktif" = karyawan masih dalam
  /// kesempatan sah untuk melakukan check-out.
  ///
  /// Prioritas pengecekan:
  /// 1. Jika jendela check-out eksplisit (`out_scan_start`–`out_scan_end`)
  ///    tersedia, gunakan itu. Ini acuan paling akurat karena konfigurasi
  ///    admin sudah mencerminkan toleransi waktu absen pulang.
  /// 2. Jika tidak ada, fallback ke jam kerja shift (`start_time`–`end_time`).
  /// 3. Tanpa info waktu sama sekali → dianggap aktif (default aman).
  ///
  /// Contoh kasus:
  /// - Shift PG 09:00-15:00, scan-out 14:30-15:30. Pukul 16:00 → jendela
  ///   scan-out sudah lewat → dianggap terlewat → check-in shift berikutnya
  ///   diizinkan (tidak menutup record shift PG yang lupa di-checkout).
  /// - Shift ML 21:00-03:00 (overnight). Pukul 22:00 masih dalam scan-out
  ///   02:30-03:30 (di sisi wall-clock 22:00 → 23:00) → masih aktif → shift
  ///   berikutnya diblokir sampai checkout dilakukan atau jendela terlewat.
  static bool _isPrevShiftStillActive(AttendanceShiftModel prev, DateTime nowInTz) {
    // 1. Acuan utama: jendela scan-out.
    if (prev.checkOutStart.isNotEmpty && prev.checkOutFinish.isNotEmpty) {
      if (isInTimeWindow(nowInTz, prev.checkOutStart, prev.checkOutFinish)) {
        return true;
      }
    }

    // 2. Fallback: jam kerja shift (mendukung overnight).
    if (prev.shiftStart.isNotEmpty && prev.shiftEnd.isNotEmpty) {
      return isInTimeWindow(nowInTz, prev.shiftStart, prev.shiftEnd);
    }

    // 3. Default aman: anggap aktif.
    return true;
  }

  // ──────────────────────────────────────────────
  // 4. BIOMETRIC & FACE TEMPLATE VALIDATION
  // ──────────────────────────────────────────────

  /// Memeriksa apakah pegawai sudah memiliki template wajah terdaftar.
  /// Sumber kebenaran ada tiga (dievaluasi berurutan):
  ///  1. SQLite lokal (`mst_face_templates`) — template yang didaftarkan
  ///     lewat perangkat ini atau marker hasil sinkronisasi API.
  ///  2. Flag `face_registered` dari server (disimpan di `mst_user` saat
  ///     login / refresh via /auth/me) — wajib dipakai agar user yang
  ///     sudah terdaftar di server (perangkat lain / oleh admin) tidak
  ///     diminta mendaftar ulang setiap kali login atau ganti perangkat.
  ///  3. Fallback terakhir: tanya langsung ke server (/auth/face/templates)
  ///     lalu simpan hasilnya ke SQLite (marker + flag). Ini menutup kasus
  ///     SQLite lokal kosong (logout / reinstall / NIK aktivasi ≠ emp_number)
  ///     dan flag basi, sehingga user yang sudah daftar tidak diminta
  ///     mendaftar ulang saat check-in.
  static Future<bool> hasFaceTemplate(String nik) async {
    if (nik.isEmpty) return false;
    try {
      final template = await FaceDatabase.getFaceTemplate(nik);
      if (template != null) return true;
    } catch (_) {}

    // Fallback: status dari server (tabel mst_user, kolom face_registered)
    try {
      final user = await UserDatabase.getUser();
      if (user != null && user['face_registered'] == true) return true;
    } catch (_) {}

    // Fallback terakhir: cek live ke server, lalu cache hasilnya ke SQLite.
    try {
      return await authService.syncFaceTemplateFromServer();
    } catch (_) {}
    return false;
  }

  // ──────────────────────────────────────────────
  // 5. GPS & TELEMETRY HELPERS
  // ──────────────────────────────────────────────

  /// Menghitung jarak antara 2 titik koordinat dalam satuan meter (Haversine formula)
  static double calculateDistanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadius = 6371000.0; // radius bumi dalam meter
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);

    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_toRadians(lat1)) * cos(_toRadians(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadius * c;
  }

  static double _toRadians(double degree) => degree * (pi / 180.0);

  /// Cek apakah berada di dalam radius target (default 100 meter)
  static bool isWithinRadius(
    double currentLat,
    double currentLon,
    double targetLat,
    double targetLon, {
    double maxRadiusMeters = 100.0,
  }) {
    final dist = calculateDistanceMeters(currentLat, currentLon, targetLat, targetLon);
    return dist <= maxRadiusMeters;
  }

  // ──────────────────────────────────────────────
  // 6. FORMATTING UTILITIES
  // ──────────────────────────────────────────────

  /// Format durasi ke string HH:mm:ss
  static String formatDuration(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  /// Menghitung durasi kerja realtime.
  /// check-in/out dari server berupa ISO 8601 lengkap (epoch absolut), jadi
  /// selisih terhadap DateTime.now() menghasilkan durasi yang benar terlepas
  /// zona waktu perangkat. JANGAN pakai getNowInEmployeeTimezone() di sini —
  /// method itu hanya mengekspresikan wall-clock, epoch-nya bukan waktu absolut.
  static Duration calculateWorkDuration(AttendanceShiftModel shift, [DateTime? nowInTz]) {
    if (!shift.isCheckedIn) return Duration.zero;

    DateTime? checkInDate = _parseDateTime(shift.clockIn!);
    if (checkInDate == null) return Duration.zero;

    if (shift.isCheckedOut) {
      DateTime? checkOutDate = _parseDateTime(shift.clockOut!);
      if (checkOutDate != null && checkOutDate.isAfter(checkInDate)) {
        return checkOutDate.difference(checkInDate);
      }
      return Duration.zero;
    }

    final now = DateTime.now();
    if (now.isAfter(checkInDate)) {
      return now.difference(checkInDate);
    }
    return Duration.zero;
  }

  static DateTime? _parseDateTime(String raw) {
    try {
      final trimmed = raw.trim();
      if (trimmed.contains('T') || trimmed.contains('-')) {
        return DateTime.tryParse(trimmed);
      }
      // If only HH:mm or HH:mm:ss, construct today with employee timezone
      final parts = trimmed.split(':');
      if (parts.length >= 2) {
        final now = DateTime.now();
        final h = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        final s = parts.length >= 3 ? int.parse(parts[2]) : 0;
        return DateTime(now.year, now.month, now.day, h, m, s);
      }
    } catch (_) {}
    return null;
  }

  /// Format tanggal Indonesia: "Senin, 20 Agu 2026"
  static String formatDateIndonesian(DateTime date) {
    const days = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
    ];

    final dayName = days[date.weekday % 7];
    final dayNum = date.day;
    final monthName = months[date.month - 1];
    final year = date.year;

    return '$dayName, $dayNum $monthName $year';
  }
}
