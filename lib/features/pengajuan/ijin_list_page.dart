import 'dart:convert';
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/pengajuan_service.dart';
import 'models/pengajuan_models.dart';
import 'pengajuan_form_page.dart';
import 'request_labels.dart';
import 'widgets/request_entry.dart';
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
        perPage: 100,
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
    final date = item['date']?.toString();
    final start = item['start_time']?.toString();
    final end = item['end_time']?.toString();
    final time = requestTimeRange(start, end);
    final duration = requestDuration(start, end);
    final reason = item['reason']?.toString().trim() ?? '';
    final id = item['id']?.toString() ?? '';
    final hasPhoto = item['has_photo'] == true;
    final latitude = item['latitude'];
    final longitude = item['longitude'];
    return RequestEntry(
      id: id,
      type: label,
      icon: _typeIcon(code),
      // Di daftar dinas semua jenisnya sama, jadi keperluannya yang membedakan.
      title: _isTrip && reason.isNotEmpty ? reason : label,
      summary: _isTrip ? null : reason,
      schedule: [?time, ?duration].join(' • '),
      date: DateTime.tryParse(date ?? ''),
      dateLabel: requestFullDate(date),
      reason: reason,
      status: item['status']?.toString() ?? 'pending',
      createdAt: item['created_at']?.toString(),
      updatedAt: item['updated_at']?.toString(),
      decidedAt: item['decided_at']?.toString(),
      decidedBy: item['decided_by_name']?.toString(),
      rejectionReason: item['rejection_reason']?.toString(),
      note: hasPhoto ? 'Ada bukti foto' : null,
      noteIcon: Icons.image_outlined,
      facts: [
        (Icons.schedule_rounded, 'Jam', time),
        (Icons.timelapse_rounded, 'Lama', duration),
        (Icons.notes_rounded, 'Catatan', item['notes']?.toString()),
      ],
      loadPhoto: hasPhoto && id.isNotEmpty ? () => _loadPhoto(id) : null,
      location: latitude is num && longitude is num ? LatLng(latitude.toDouble(), longitude.toDouble()) : null,
      onEdit: id.isEmpty
          ? null
          : (context) => Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => PengajuanFormPage(type: formType, editItem: IjinModel.fromJson(item)),
                ),
              ),
    );
  }

  static Future<Uint8List?> _loadPhoto(String id) async {
    final result = await pengajuanService.getIjin(id);
    final data = result.data;
    final photo = result.success && data is Map ? data['attachment_photo']?.toString() ?? '' : '';
    if (photo.isEmpty) return null;
    try {
      // Aplikasi mengirim base64 polos; portal menambahkan awalan `data:image/…`.
      return base64Decode(photo.substring(photo.indexOf(',') + 1).replaceAll(RegExp(r'\s'), ''));
    } on FormatException {
      return null;
    }
  }

  /// Nama jenis berasal dari master portal, jadi dicocokkan dari kata kuncinya.
  IconData _typeIcon(String? code) {
    final name = '${code ?? ''} ${permissionTypeLabel(code)}'.toLowerCase();
    if (_isTrip || name.contains('dinas')) return Icons.flight_takeoff_rounded;
    if (name.contains('sakit')) return Icons.healing_rounded;
    if (name.contains('terlambat')) return Icons.alarm_rounded;
    if (name.contains('pulang')) return Icons.logout_rounded;
    if (name.contains('keluar') && !name.contains('keluarga')) return Icons.directions_walk_rounded;
    if (name.contains('pribadi') || name.contains('keluarga')) return Icons.person_outline_rounded;
    if (name.contains('lembur')) return Icons.more_time_rounded;
    return Icons.assignment_rounded;
  }
}
