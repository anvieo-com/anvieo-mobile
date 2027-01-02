/// Tulisan yang dipakai bersama di daftar, detail, dan formulir pengajuan.
library;

import 'models/pengajuan_models.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const _fullMonths = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];
const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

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

/// `Senin`, `Des`, `Desember 2026`: potongan tanggal untuk ubin dan judul bulan.
String requestDayName(DateTime date) => _days[date.weekday - 1];
String requestMonthShort(DateTime date) => _months[date.month - 1];
String requestMonthYear(DateTime date) => '${_fullMonths[date.month - 1]} ${date.year}';

/// `2026-12-28` → `Senin, 28 Desember 2026`.
String requestFullDate(String? iso) {
  final date = DateTime.tryParse(iso ?? '');
  return date == null ? requestDate(iso) : '${requestDayName(date)}, ${date.day} ${requestMonthYear(date)}';
}

/// Waktu kejadian menurut jam HP: `28 Des 2026, 08:12`. Null bila kosong.
String? requestTimestamp(String? iso) {
  final time = DateTime.tryParse(iso ?? '')?.toLocal();
  if (time == null) return null;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.day} ${requestMonthShort(time)} ${time.year}, ${two(time.hour)}:${two(time.minute)}';
}

/// `hari ini`, `kemarin`, `3 hari lalu`; lebih dari 30 hari ditulis tanggalnya.
String? requestAge(String? iso, {DateTime? now}) {
  final time = DateTime.tryParse(iso ?? '')?.toLocal();
  if (time == null) return null;
  final today = now ?? DateTime.now();
  final days = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(time.year, time.month, time.day))
      .inDays;
  if (days <= 0) return 'hari ini';
  if (days == 1) return 'kemarin';
  return days <= 30 ? '$days hari lalu' : '${time.day} ${requestMonthShort(time)} ${time.year}';
}

/// Lama dari `08:00` sampai `10:30` → `2 jam 30 menit`. Null bila jamnya tidak
/// lengkap atau jam selesai tidak sesudah jam mulai.
String? requestDuration(String? start, String? end) {
  int? minutes(String? value) {
    final parts = (value ?? '').split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    return hour == null || minute == null ? null : hour * 60 + minute;
  }

  final from = minutes(start);
  final to = minutes(end);
  if (from == null || to == null || to <= from) return null;
  final length = to - from;
  return [
    if (length >= 60) '${length ~/ 60} jam',
    if (length % 60 > 0) '${length % 60} menit',
  ].join(' ');
}
