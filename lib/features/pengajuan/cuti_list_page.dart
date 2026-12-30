import 'package:material_ui/material_ui.dart';

import '../../core/services/pengajuan_service.dart';
import 'request_labels.dart';
import 'widgets/request_list_page.dart';

class CutiListPage extends StatelessWidget {
  const CutiListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return RequestListPage(
      title: 'Daftar Cuti',
      formType: 'Cuti',
      icon: Icons.event_busy_rounded,
      color: const Color(0xFFB45309),
      load: () => pengajuanService.listCuti(page: 1, perPage: 50),
      toEntry: _toEntry,
      delete: pengajuanService.deleteCuti,
    );
  }

  static RequestEntry _toEntry(Map<String, dynamic> item) {
    final label = leaveTypeLabel(item['leave_type']?.toString());
    final range = requestDateRange(item['start_date']?.toString(), item['end_date']?.toString());
    final days = item['total_days'] == null ? null : '${item['total_days']} hari';
    final reason = item['reason']?.toString() ?? '-';
    final isPaid = item['is_paid'] == true;
    return RequestEntry(
      id: item['id']?.toString() ?? '',
      title: label,
      subtitle: [range, ?days].join(' • '),
      reason: reason,
      status: item['status']?.toString() ?? 'pending',
      note: isPaid ? 'Cuti dibayar' : null,
      noteIcon: Icons.payments_outlined,
      details: [
        ('Pembayaran', isPaid ? 'Dibayar' : 'Tidak dibayar'),
        ('Alasan', reason),
        ('Catatan', item['notes']?.toString()),
        ('Alasan ditolak', (item['rejection_reason'] ?? item['rejected_reason'])?.toString()),
      ],
    );
  }
}
