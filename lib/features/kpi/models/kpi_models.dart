class KpiDashboard {
  final String employeeId;
  final String empNumber;
  final String name;
  final int year;
  final KpiAttendance attendance;
  final KpiLateDetail lateDetail;
  final KpiPermissionLeave permissionLeave;
  final KpiLeaveQuota leaveQuota;
  final KpiOvertime overtime;
  final KpiIntegrity integrity;
  final KpiWorkDuration workDuration;
  final String generatedAt;

  KpiDashboard({
    required this.employeeId,
    required this.empNumber,
    required this.name,
    required this.year,
    required this.attendance,
    required this.lateDetail,
    required this.permissionLeave,
    required this.leaveQuota,
    required this.overtime,
    required this.integrity,
    required this.workDuration,
    required this.generatedAt,
  });

  factory KpiDashboard.fromJson(Map<String, dynamic> json) {
    final att = (json['attendance'] as Map?)?.cast<String, dynamic>() ?? const {};
    final late = (json['late_detail'] as Map?)?.cast<String, dynamic>() ?? const {};
    final pl = (json['permission_leave'] as Map?)?.cast<String, dynamic>() ?? const {};
    final lq = (json['leave_quota'] as Map?)?.cast<String, dynamic>() ?? const {};
    final ov = (json['overtime'] as Map?)?.cast<String, dynamic>() ?? const {};
    final it = (json['integrity'] as Map?)?.cast<String, dynamic>() ?? const {};
    final wd = (json['work_duration'] as Map?)?.cast<String, dynamic>() ?? const {};

    return KpiDashboard(
      employeeId: json['employee_id']?.toString() ?? '',
      empNumber: json['emp_number']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      attendance: KpiAttendance.fromJson(att),
      lateDetail: KpiLateDetail.fromJson(late),
      permissionLeave: KpiPermissionLeave.fromJson(pl),
      leaveQuota: KpiLeaveQuota.fromJson(lq),
      overtime: KpiOvertime.fromJson(ov),
      integrity: KpiIntegrity.fromJson(it),
      workDuration: KpiWorkDuration.fromJson(wd),
      generatedAt: json['generated_at']?.toString() ?? '',
    );
  }

  /// Skor keseluruhan 0-100, dihitung dari metrik utama.
  /// attendance_rate berbobot 60%, punctuality_rate 40%.
  double get overallScore {
    final att = attendance.attendanceRate;
    final punct = attendance.punctualityRate;
    final score = (att * 0.6) + (punct * 0.4);
    if (score.isNaN || score.isInfinite) return 0.0;
    return score.clamp(0, 100);
  }

  String get overallGrade {
    final s = overallScore;
    if (s >= 90) return 'Sangat Baik';
    if (s >= 80) return 'Baik';
    if (s >= 70) return 'Cukup';
    if (s >= 60) return 'Kurang';
    return 'Perlu Perbaikan';
  }
}

class KpiAttendance {
  final int totalScheduledDays;
  final int totalPresent;
  final int totalAbsent;
  final int totalLate;
  final int totalEarlyOut;
  final int totalForceClockOut;
  final double attendanceRate;
  final double punctualityRate;

  KpiAttendance({
    required this.totalScheduledDays,
    required this.totalPresent,
    required this.totalAbsent,
    required this.totalLate,
    required this.totalEarlyOut,
    required this.totalForceClockOut,
    required this.attendanceRate,
    required this.punctualityRate,
  });

  factory KpiAttendance.fromJson(Map<String, dynamic> json) {
    double d(String k) => (json[k] as num?)?.toDouble() ?? 0.0;
    int i(String k) => (json[k] as num?)?.toInt() ?? 0;

    return KpiAttendance(
      totalScheduledDays: i('total_scheduled_days'),
      totalPresent: i('total_present'),
      totalAbsent: i('total_absent'),
      totalLate: i('total_late'),
      totalEarlyOut: i('total_early_out'),
      totalForceClockOut: i('total_force_clock_out'),
      attendanceRate: d('attendance_rate'),
      punctualityRate: d('punctuality_rate'),
    );
  }
}

class KpiLateDetail {
  final int count;
  final int totalMinutes;
  final double avgMinutes;

  KpiLateDetail({required this.count, required this.totalMinutes, required this.avgMinutes});

  factory KpiLateDetail.fromJson(Map<String, dynamic> json) => KpiLateDetail(
        count: (json['count'] as num?)?.toInt() ?? 0,
        totalMinutes: (json['total_minutes'] as num?)?.toInt() ?? 0,
        avgMinutes: (json['avg_minutes'] as num?)?.toDouble() ?? 0.0,
      );
}

class KpiPermissionLeave {
  final int permissionCount;
  final int leaveCount;
  final int sickCount;

  KpiPermissionLeave({required this.permissionCount, required this.leaveCount, required this.sickCount});

  factory KpiPermissionLeave.fromJson(Map<String, dynamic> json) => KpiPermissionLeave(
        permissionCount: (json['permission_count'] as num?)?.toInt() ?? 0,
        leaveCount: (json['leave_count'] as num?)?.toInt() ?? 0,
        sickCount: (json['sick_count'] as num?)?.toInt() ?? 0,
      );
}

class KpiLeaveQuota {
  final int annualQuota;
  final int annualUsed;
  final int annualRemaining;
  final int sickQuota;
  final int sickUsed;
  final int carryForwardDays;
  final int carryForwardUsed;

  KpiLeaveQuota({
    required this.annualQuota,
    required this.annualUsed,
    required this.annualRemaining,
    required this.sickQuota,
    required this.sickUsed,
    required this.carryForwardDays,
    required this.carryForwardUsed,
  });

  factory KpiLeaveQuota.fromJson(Map<String, dynamic> json) => KpiLeaveQuota(
        annualQuota: (json['annual_quota'] as num?)?.toInt() ?? 0,
        annualUsed: (json['annual_used'] as num?)?.toInt() ?? 0,
        annualRemaining: (json['annual_remaining'] as num?)?.toInt() ?? 0,
        sickQuota: (json['sick_quota'] as num?)?.toInt() ?? 0,
        sickUsed: (json['sick_used'] as num?)?.toInt() ?? 0,
        carryForwardDays: (json['carry_forward_days'] as num?)?.toInt() ?? 0,
        carryForwardUsed: (json['carry_forward_used'] as num?)?.toInt() ?? 0,
      );

  double get annualUsedPercent => annualQuota > 0 ? (annualUsed / annualQuota * 100).clamp(0, 100) : 0.0;
  double get sickUsedPercent => sickQuota > 0 ? (sickUsed / sickQuota * 100).clamp(0, 100) : 0.0;
}

class KpiOvertime {
  final int requests;
  final int approved;
  final double totalHours;

  KpiOvertime({required this.requests, required this.approved, required this.totalHours});

  factory KpiOvertime.fromJson(Map<String, dynamic> json) => KpiOvertime(
        requests: (json['requests'] as num?)?.toInt() ?? 0,
        approved: (json['approved'] as num?)?.toInt() ?? 0,
        totalHours: (json['total_hours'] as num?)?.toDouble() ?? 0.0,
      );
}

class KpiIntegrity {
  final int fakeGpsCount;
  final int outsideRadiusCount;
  final int deepFakeCount;
  final String riskLevel;

  KpiIntegrity({
    required this.fakeGpsCount,
    required this.outsideRadiusCount,
    required this.deepFakeCount,
    required this.riskLevel,
  });

  factory KpiIntegrity.fromJson(Map<String, dynamic> json) => KpiIntegrity(
        fakeGpsCount: (json['fake_gps_count'] as num?)?.toInt() ?? 0,
        outsideRadiusCount: (json['outside_radius_count'] as num?)?.toInt() ?? 0,
        deepFakeCount: (json['deep_fake_count'] as num?)?.toInt() ?? 0,
        riskLevel: json['risk_level']?.toString() ?? 'low',
      );

  int get totalViolations => fakeGpsCount + outsideRadiusCount + deepFakeCount;
}

class KpiWorkDuration {
  final int totalMinutes;
  final double totalHours;
  final double avgMinutesPerDay;

  KpiWorkDuration({required this.totalMinutes, required this.totalHours, required this.avgMinutesPerDay});

  factory KpiWorkDuration.fromJson(Map<String, dynamic> json) => KpiWorkDuration(
        totalMinutes: (json['total_minutes'] as num?)?.toInt() ?? 0,
        totalHours: (json['total_hours'] as num?)?.toDouble() ?? 0.0,
        avgMinutesPerDay: (json['avg_minutes_per_day'] as num?)?.toDouble() ?? 0.0,
      );
}
