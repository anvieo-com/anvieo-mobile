/// Tulisan yang dipakai bersama di daftar, detail, dan formulir pengajuan.
library;

import 'models/pengajuan_models.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

String _key(String code) => code.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

/// Kode jenis ijin dari server → label Indonesia. Kode lain tampil apa adanya.
String permissionTypeLabel(String? code) => switch (_key(code ?? '')) {
      '' => 'Ijin',
      'late' => 'Terlambat',
      'early_out' => 'Pulang Cepat',
      'personal' => 'Keperluan Pribadi',
      'keluar' => 'Ijin Keluar',
      'sakit' => 'Sakit',
      'dinas' => 'Dinas',
      'lembur' => 'Lembur',
      _ => code!,
    };

/// Kode jenis cuti dari server → label Indonesia. Kode lain tampil apa adanya.
String leaveTypeLabel(String? code) => switch (_key(code ?? '')) {
      '' => 'Cuti',
      'annual' => 'Cuti Tahunan',
      'sick' => 'Cuti Sakit',
      'maternity' => 'Cuti Hamil',
      'paternity' => 'Cuti Ayah',
      'personal' => 'Cuti Pribadi',
      _ => code!,
    };

/// `Terpakai 3 dari 12 hari • 2 hari menunggu persetujuan`.
String leaveUsage(LeaveQuota quota) => [
      'Terpakai ${quota.used} dari ${quota.total} hari',
      if (quota.pending > 0) '${quota.pending} hari menunggu persetujuan',
    ].join(' • ');

/// `2026-12-30` → `30 Des 2026`.
String requestDate(String? iso) {
  final date = DateTime.tryParse(iso ?? '');
  if (date == null) return iso == null || iso.isEmpty ? '-' : iso;
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}

/// Rentang ringkas: `28–30 Des 2026`, `28 Des 2026 – 2 Jan 2027`.
String requestDateRange(String? startIso, String? endIso) {
  final start = DateTime.tryParse(startIso ?? '');
  final end = DateTime.tryParse(endIso ?? '');
  if (start == null || end == null || start == end) return requestDate(startIso);
  if (start.year == end.year && start.month == end.month) {
    return '${start.day}–${requestDate(endIso)}';
  }
  return '${requestDate(startIso)} – ${requestDate(endIso)}';
}

/// `08:00`–`10:00`; null bila jam mulai tidak diisi.
String? requestTimeRange(String? start, String? end) {
  String? clock(String? value) {
    if (value == null || value.isEmpty) return null;
    return value.length > 5 ? value.substring(0, 5) : value;
  }

  final from = clock(start);
  final to = clock(end);
  if (from == null) return null;
  return to == null ? from : '$from–$to';
}
