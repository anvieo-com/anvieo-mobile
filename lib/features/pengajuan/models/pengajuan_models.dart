class PengajuanCategorySummary {
  final int total;
  final int pending;
  final int approved;

  const PengajuanCategorySummary({
    required this.total,
    required this.pending,
    required this.approved,
  });

  factory PengajuanCategorySummary.fromJson(Map<String, dynamic> json) {
    return PengajuanCategorySummary(
      total: json['total'] is int ? json['total'] : int.tryParse(json['total']?.toString() ?? '0') ?? 0,
      pending: json['pending'] is int ? json['pending'] : int.tryParse(json['pending']?.toString() ?? '0') ?? 0,
      approved: json['approved'] is int ? json['approved'] : int.tryParse(json['approved']?.toString() ?? '0') ?? 0,
    );
  }
}

class PengajuanSummary {
  final int year;
  final PengajuanCategorySummary ijin;
  final PengajuanCategorySummary cuti;

  const PengajuanSummary({
    required this.year,
    required this.ijin,
    required this.cuti,
  });

  factory PengajuanSummary.fromJson(Map<String, dynamic> json) {
    final ijin = json['ijin'];
    final cuti = json['cuti'];
    return PengajuanSummary(
      year: json['year'] is int ? json['year'] : int.tryParse(json['year']?.toString() ?? '0') ?? 0,
      ijin: ijin is Map<String, dynamic>
          ? PengajuanCategorySummary.fromJson(ijin)
          : const PengajuanCategorySummary(total: 0, pending: 0, approved: 0),
      cuti: cuti is Map<String, dynamic>
          ? PengajuanCategorySummary.fromJson(cuti)
          : const PengajuanCategorySummary(total: 0, pending: 0, approved: 0),
    );
  }
}

class IjinModel {
  final String id;
  final String permissionType;
  final String date;
  final String reason;
  final String status;
  final String? startTime;
  final String? endTime;
  final bool hasPhoto;
  final String? createdAt;

  const IjinModel({
    required this.id,
    required this.permissionType,
    required this.date,
    required this.reason,
    required this.status,
    this.startTime,
    this.endTime,
    this.hasPhoto = false,
    this.createdAt,
  });

  factory IjinModel.fromJson(Map<String, dynamic> json) {
    return IjinModel(
      id: json['id']?.toString() ?? '',
      permissionType: json['permission_type']?.toString() ?? 'Ijin',
      date: json['date']?.toString() ?? '',
      reason: json['reason']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'pending',
      startTime: json['start_time']?.toString(),
      endTime: json['end_time']?.toString(),
      hasPhoto: json['has_photo'] == true,
      createdAt: json['created_at']?.toString(),
    );
  }
}

class CutiModel {
  final String id;
  final String leaveType;
  final String startDate;
  final String endDate;
  final int? totalDays;
  final String reason;
  final String status;
  final bool isPaid;
  final String? createdAt;

  const CutiModel({
    required this.id,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    this.totalDays,
    required this.reason,
    required this.status,
    this.isPaid = false,
    this.createdAt,
  });

  factory CutiModel.fromJson(Map<String, dynamic> json) {
    final totalDays = json['total_days'];
    return CutiModel(
      id: json['id']?.toString() ?? '',
      leaveType: json['leave_type']?.toString() ?? 'Cuti',
      startDate: json['start_date']?.toString() ?? '',
      endDate: json['end_date']?.toString() ?? '',
      totalDays: totalDays is int ? totalDays : int.tryParse(totalDays?.toString() ?? ''),
      reason: json['reason']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'pending',
      isPaid: json['is_paid'] == true,
      createdAt: json['created_at']?.toString(),
    );
  }
}

/// Satu jenis cuti dari master di portal beserta kuota karyawan pada [year].
class LeaveQuota {
  final String name;
  final String? description;
  final bool isPaid;
  final int year;
  final int total;
  final int used;

  /// Hari yang sudah diajukan dan masih menunggu persetujuan.
  final int pending;
  final int remaining;

  /// Data karyawan yang harus dilengkapi HR dulu sebelum jenis ini bisa diajukan.
  final String? blockedReason;

  const LeaveQuota({
    required this.name,
    this.description,
    this.isPaid = true,
    required this.year,
    required this.total,
    required this.used,
    required this.pending,
    required this.remaining,
    this.blockedReason,
  });

  factory LeaveQuota.fromJson(Map<String, dynamic> json, {required int year}) {
    int days(String key) => (json[key] as num?)?.toInt() ?? 0;
    return LeaveQuota(
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      isPaid: json['is_paid'] != false,
      year: (json['year'] as num?)?.toInt() ?? year,
      total: days('total_days'),
      used: days('used_days'),
      pending: days('pending_days'),
      remaining: days('remaining_days'),
      blockedReason: json['blocked_reason']?.toString(),
    );
  }

  /// HR belum mengisi jumlah harinya di portal.
  bool get isUnset => total <= 0;
  bool get canRequest => remaining > 0 && blockedReason == null;
}
