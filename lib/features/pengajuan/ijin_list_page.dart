import 'package:material_ui/material_ui.dart';

import '../../core/services/pengajuan_service.dart';
import 'request_labels.dart';
import 'widgets/request_list_page.dart';

/// Daftar ijin. Dengan [permissionType] 'dinas' menjadi daftar dinas.
class IjinListPage extends StatelessWidget {
  /// Judul halaman list (mis. "Daftar Ijin", "Daftar Dinas").
  final String title;

  /// Jika diisi, hanya pengajuan dengan jenis ini yang ditampilkan (mis. 'dinas').
  final String? permissionType;

  /// Jenis ijin yang dikecualikan dari daftar (mis. ['dinas']).
  final List<String> excludeTypes;

  /// Jenis form yang dibuka dari tombol ajukan (default 'Ijin').
  final String formType;

  const IjinListPage({
    super.key,
    this.title = 'Daftar Ijin',
    this.permissionType,
    this.excludeTypes = const ['dinas'],
    this.formType = 'Ijin',
  });

  bool get _isTrip => permissionType?.toLowerCase() == 'dinas';

  @override
  Widget build(BuildContext context) {
    return RequestListPage(
      title: title,
      formType: formType,
      icon: _isTrip ? Icons.flight_takeoff_rounded : Icons.assignment_rounded,
      color: _isTrip ? const Color(0xFF0F766E) : const Color(0xFF2563EB),
      load: () => pengajuanService.listIjin(
        page: 1,
        perPage: 50,
        permissionType: permissionType,
        excludeTypes: excludeTypes.isNotEmpty ? excludeTypes.join(',') : null,
      ),
      toEntry: _toEntry,
      delete: pengajuanService.deleteIjin,
    );
  }

  RequestEntry? _toEntry(Map<String, dynamic> item) {
    // Saringan yang sama dengan server, untuk server lama yang mengabaikannya.
    final code = item['permission_type']?.toString();
    final type = (code ?? '').toLowerCase();
    final wanted = permissionType?.toLowerCase() ?? '';
    if (wanted.isNotEmpty && type != wanted) return null;
    if (excludeTypes.contains(type)) return null;

    final label = permissionTypeLabel(code);
    final date = requestDate(item['date']?.toString());
    final time = requestTimeRange(item['start_time']?.toString(), item['end_time']?.toString());
    final reason = item['reason']?.toString() ?? '-';
    final hasPhoto = item['has_photo'] == true;
    return RequestEntry(
      id: item['id']?.toString() ?? '',
      // Di daftar dinas semua jenisnya sama, jadi tanggalnya yang membedakan.
      title: _isTrip ? date : label,
      subtitle: _isTrip ? (time ?? label) : [date, ?time].join(' • '),
      reason: reason,
      status: item['status']?.toString() ?? 'pending',
      note: hasPhoto ? 'Ada bukti foto' : null,
      noteIcon: Icons.image_outlined,
      details: [
        ('Alasan', reason),
        ('Catatan', item['notes']?.toString()),
        ('Bukti foto', hasPhoto ? 'Terlampir' : null),
        ('Alasan ditolak', (item['rejection_reason'] ?? item['rejected_reason'])?.toString()),
      ],
    );
  }
}
