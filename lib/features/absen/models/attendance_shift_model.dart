import 'dart:convert';

/// Model untuk data istirahat shift
class ShiftBreakModel {
  final String? startTime;
  final String? endTime;
  final int? durationMinutes;
  final String? notes;

  const ShiftBreakModel({
    this.startTime,
    this.endTime,
    this.durationMinutes,
    this.notes,
  });

  bool get isActive =>
      (startTime != null && startTime!.trim().isNotEmpty) &&
      (endTime == null || endTime!.trim().isEmpty);
  bool get isFinished =>
      (startTime != null && startTime!.trim().isNotEmpty) &&
      (endTime != null && endTime!.trim().isNotEmpty);

  factory ShiftBreakModel.fromJson(Map<String, dynamic> json) {
    return ShiftBreakModel(
      startTime: json['start_time']?.toString() ??
          json['break_start_time']?.toString() ??
          json['actual_break_start']?.toString(),
      endTime: json['end_time']?.toString() ??
          json['break_end_time']?.toString() ??
          json['actual_break_end']?.toString(),
      durationMinutes: json['duration_minutes'] is int
          ? json['duration_minutes']
          : int.tryParse(json['duration_minutes']?.toString() ?? ''),
      notes: json['notes']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'start_time': startTime,
      'end_time': endTime,
      'duration_minutes': durationMinutes,
      'notes': notes,
    };
  }

  ShiftBreakModel copyWith({
    String? startTime,
    String? endTime,
    int? durationMinutes,
    String? notes,
  }) {
    return ShiftBreakModel(
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      notes: notes ?? this.notes,
    );
  }
}

/// Model untuk item kartu shift absensi
class AttendanceShiftModel {
  final dynamic idShift;
  final String shiftName;
  final String checkInStart; // e.g. "07:00:00" or "07:00"
  final String checkInFinish; // e.g. "09:00:00" or "09:00"
  final String checkOutStart; // e.g. "16:00:00" or "16:00"
  final String checkOutFinish; // e.g. "18:30:00" or "18:30"
  final String breakStart; // e.g. "12:00"
  final String breakFinish; // e.g. "13:00"
  final String shiftStart; // jam mulai shift, e.g. "08:00"
  final String shiftEnd; // jam selesai shift, e.g. "17:00"; overnight bisa "03:00"
  final String employeeTimezone; // e.g. "Asia/Jakarta", "WIB", "Asia/Makassar", "UTC+7"
  final String? clockIn; // e.g. "2026-08-20 08:05:12" or "08:05"
  final String? clockOut; // e.g. "2026-08-20 17:10:45" or "17:10"
  final String? clockInAddress;
  final String? clockOutAddress;
  final String? uuidAtt;
  final String? attendanceDate; // tanggal absensi record ini, e.g. "2026-08-26"
  final String unitBisnis;
  final String? cabangNama;
  final String? gudangNama;
  final ShiftBreakModel? breakRecord;

  const AttendanceShiftModel({
    required this.idShift,
    required this.shiftName,
    required this.checkInStart,
    required this.checkInFinish,
    required this.checkOutStart,
    required this.checkOutFinish,
    required this.breakStart,
    required this.breakFinish,
    this.shiftStart = '',
    this.shiftEnd = '',
    this.employeeTimezone = 'Asia/Jakarta',
    this.clockIn,
    this.clockOut,
    this.clockInAddress,
    this.clockOutAddress,
    this.uuidAtt,
    this.attendanceDate,
    this.unitBisnis = 'ANVIEO Enterprise',
    this.cabangNama,
    this.gudangNama,
    this.breakRecord,
  });

  /// True jika sudah check-in pada shift ini
  bool get isCheckedIn => clockIn != null && clockIn!.trim().isNotEmpty;

  /// True jika sudah check-out pada shift ini
  bool get isCheckedOut => clockOut != null && clockOut!.trim().isNotEmpty;

  /// True jika shift telah selesai sepenuhnya (Check-in & Check-out sukses)
  bool get isCompleted => isCheckedIn && isCheckedOut;

  /// True jika sedang dalam durasi istirahat (Mulai istirahat tapi belum selesai)
  bool get isBreakActive => breakRecord?.isActive ?? false;

  /// True jika sudah menyelesaikan istirahat hari ini
  bool get hasFinishedBreak => breakRecord?.isFinished ?? false;

  /// Batas akhir check-in yang efektif: ketat mengikuti batas scan-in
  /// (`in_scan_end`) yang dikonfigurasi admin. Di luar jam ini check-in
  /// wajib disable. Fallback ke jam selesai shift hanya bila scan-end
  /// kosong (data shift legacy tanpa jendela scan).
  String get effectiveCheckInFinish {
    final scanEnd = checkInFinish.trim();
    if (scanEnd.isNotEmpty) return scanEnd;
    final start = shiftStart.trim();
    final end = shiftEnd.trim();
    if (end.isNotEmpty && end != start) return end;
    return '';
  }

  /// Jendela check-in untuk ditampilkan ke user, e.g. "07:00 - 17:00"
  String get displayCheckInWindow =>
      '${_shortTime(checkInStart)} - ${_shortTime(effectiveCheckInFinish)}';

  /// Jam kerja shift, e.g. "08:00 - 17:00" atau "21:00 - 03:00".
  /// String kosong jika data shift tidak lengkap.
  String get displayWorkHours {
    final s = _shortTime(shiftStart);
    final e = _shortTime(shiftEnd);
    if (s.isEmpty || e.isEmpty) return '';
    return '$s - $e';
  }

  static String _shortTime(String t) {
    final trimmed = t.trim();
    final parts = trimmed.split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1]}';
    }
    return trimmed;
  }

  /// Format waktu display check-in (HH:mm)
  String get displayCheckInTime {
    if (!isCheckedIn) return '--:--';
    return _extractTime(clockIn!);
  }

  /// Format waktu display check-out (HH:mm)
  String get displayCheckOutTime {
    if (!isCheckedOut) return '--:--';
    return _extractTime(clockOut!);
  }

  /// Format jadwal istirahat display.
  /// Jika master shift tidak punya jam istirahat, tampilkan '-'
  /// (bukan " - " yang terlihat seperti data hilang).
  String get displayBreakSchedule {
    final start = breakStart.trim();
    final finish = breakFinish.trim();
    if (start.isEmpty && finish.isEmpty) return '-';
    if (finish.isEmpty) return start;
    if (start.isEmpty) return finish;
    return '$start - $finish';
  }

  static String _extractTime(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '-' || trimmed == '--:--') return '--:--';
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
    if (hm.length >= 2) {
      return '${hm[0].padLeft(2, '0')}:${hm[1].padLeft(2, '0')}';
    }
    return trimmed;
  }

  factory AttendanceShiftModel.fromJson(Map<String, dynamic> json) {
    return AttendanceShiftModel(
      idShift: json['id_shift'] ?? json['shift_id'] ?? 1,
      shiftName: json['shift_name']?.toString() ?? 'Shift Normal',
      checkInStart: json['check_in_start']?.toString() ?? '07:00',
      checkInFinish: json['check_in_finish']?.toString() ?? '09:00',
      checkOutStart: json['check_out_start']?.toString() ?? '16:00',
      checkOutFinish: json['check_out_finish']?.toString() ?? '19:00',
      breakStart: json['break_start']?.toString() ?? '12:00',
      breakFinish: json['break_finish']?.toString() ?? '13:00',
      shiftStart: json['start_time']?.toString() ?? '',
      shiftEnd: json['end_time']?.toString() ?? '',
      employeeTimezone: json['employee_timezone']?.toString() ?? 'Asia/Jakarta',
      clockIn: json['clock_in']?.toString() ?? json['check_in_at']?.toString(),
      clockOut: json['clock_out']?.toString() ?? json['check_out_at']?.toString(),
      clockInAddress: json['clock_in_address']?.toString() ?? json['address']?.toString(),
      clockOutAddress: json['clock_out_address']?.toString(),
      uuidAtt: json['uuid_att']?.toString() ?? json['id_absensi']?.toString(),
      attendanceDate: json['attendance_date']?.toString(),
      unitBisnis: json['unit_bisnis']?.toString() ?? 'ANVIEO Enterprise',
      cabangNama: json['cabang_nama']?.toString(),
      gudangNama: json['gudang_nama']?.toString(),
      breakRecord: json['break_record'] != null
          ? ShiftBreakModel.fromJson(
              json['break_record'] is String ? jsonDecode(json['break_record']) : json['break_record'])
          : ((json['break_start_time'] != null || json['actual_break_start'] != null)
              ? ShiftBreakModel(
                  startTime: json['break_start_time']?.toString() ?? json['actual_break_start']?.toString(),
                  endTime: json['break_end_time']?.toString() ?? json['actual_break_end']?.toString(),
                )
              : null),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id_shift': idShift,
      'shift_name': shiftName,
      'check_in_start': checkInStart,
      'check_in_finish': checkInFinish,
      'check_out_start': checkOutStart,
      'check_out_finish': checkOutFinish,
      'break_start': breakStart,
      'break_finish': breakFinish,
      'start_time': shiftStart,
      'end_time': shiftEnd,
      'employee_timezone': employeeTimezone,
      'clock_in': clockIn,
      'clock_out': clockOut,
      'clock_in_address': clockInAddress,
      'clock_out_address': clockOutAddress,
      'uuid_att': uuidAtt,
      'attendance_date': attendanceDate,
      'unit_bisnis': unitBisnis,
      'cabang_nama': cabangNama,
      'gudang_nama': gudangNama,
      'break_record': breakRecord?.toJson(),
    };
  }

  AttendanceShiftModel copyWith({
    dynamic idShift,
    String? shiftName,
    String? checkInStart,
    String? checkInFinish,
    String? checkOutStart,
    String? checkOutFinish,
    String? breakStart,
    String? breakFinish,
    String? shiftStart,
    String? shiftEnd,
    String? employeeTimezone,
    String? clockIn,
    String? clockOut,
    String? clockInAddress,
    String? clockOutAddress,
    String? uuidAtt,
    String? attendanceDate,
    String? unitBisnis,
    String? cabangNama,
    String? gudangNama,
    ShiftBreakModel? breakRecord,
    bool clearBreakRecord = false,
  }) {
    return AttendanceShiftModel(
      idShift: idShift ?? this.idShift,
      shiftName: shiftName ?? this.shiftName,
      checkInStart: checkInStart ?? this.checkInStart,
      checkInFinish: checkInFinish ?? this.checkInFinish,
      checkOutStart: checkOutStart ?? this.checkOutStart,
      checkOutFinish: checkOutFinish ?? this.checkOutFinish,
      breakStart: breakStart ?? this.breakStart,
      breakFinish: breakFinish ?? this.breakFinish,
      shiftStart: shiftStart ?? this.shiftStart,
      shiftEnd: shiftEnd ?? this.shiftEnd,
      employeeTimezone: employeeTimezone ?? this.employeeTimezone,
      clockIn: clockIn ?? this.clockIn,
      clockOut: clockOut ?? this.clockOut,
      clockInAddress: clockInAddress ?? this.clockInAddress,
      clockOutAddress: clockOutAddress ?? this.clockOutAddress,
      uuidAtt: uuidAtt ?? this.uuidAtt,
      attendanceDate: attendanceDate ?? this.attendanceDate,
      unitBisnis: unitBisnis ?? this.unitBisnis,
      cabangNama: cabangNama ?? this.cabangNama,
      gudangNama: gudangNama ?? this.gudangNama,
      breakRecord: clearBreakRecord ? null : (breakRecord ?? this.breakRecord),
    );
  }
}
