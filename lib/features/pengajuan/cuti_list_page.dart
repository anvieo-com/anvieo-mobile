import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';
import '../../core/services/pengajuan_service.dart';
import '../pengajuan/pengajuan_form_page.dart';

class CutiListPage extends StatefulWidget {
  const CutiListPage({super.key});

  @override
  State<CutiListPage> createState() => _CutiListPageState();
}

class _CutiListPageState extends State<CutiListPage> {
  final List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await pengajuanService.listCuti(page: 1, perPage: 50);

    if (!mounted) return;

    if (result.success && result.data is Map<String, dynamic>) {
      final data = result.data as Map<String, dynamic>;
      final items = data['items'] as List<dynamic>? ?? [];
      setState(() {
        _items.clear();
        for (final item in items) {
          if (item is Map<String, dynamic>) {
            _items.add(item);
          }
        }
        _isLoading = false;
      });
    } else {
      setState(() {
        _errorMessage = result.message.isNotEmpty ? result.message : 'Gagal memuat data';
        _isLoading = false;
      });
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return const Color(0xFF22C55E);
      case 'rejected':
        return const Color(0xFFEF4444);
      case 'pending':
      default:
        return const Color(0xFFF59E0B);
    }
  }

  String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return 'Disetujui';
      case 'rejected':
        return 'Ditolak';
      case 'pending':
      default:
        return 'Menunggu';
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    try {
      final dt = DateTime.tryParse(dateStr);
      if (dt == null) return dateStr;
      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return dateStr;
    }
  }

  String _leaveTypeLabel(String? type) {
    switch (type?.toLowerCase()) {
      case 'annual':
        return 'Cuti Tahunan';
      case 'sick':
        return 'Cuti Sakit';
      case 'maternity':
        return 'Cuti Hamil';
      case 'paternity':
        return 'Cuti Ayah';
      case 'personal':
        return 'Cuti Pribadi';
      default:
        return type ?? 'Cuti';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Daftar Cuti'),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppColors.primary,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _errorMessage != null
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                        Icon(Icons.wifi_off_rounded, size: 48, color: AppColors.textHint.withValues(alpha: 0.4)),
                        const SizedBox(height: 16),
                        Text('Gagal memuat data', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textHint)),
                        const SizedBox(height: 6),
                        Text(_errorMessage!, style: TextStyle(fontSize: 12, color: AppColors.textHint), textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _loadData,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Coba lagi'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    )
                  : _items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                            Icon(Icons.event_busy_outlined, size: 48, color: AppColors.textHint.withValues(alpha: 0.4)),
                            const SizedBox(height: 16),
                            Text('Belum ada data cuti', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textHint)),
                            const SizedBox(height: 6),
                            Text('Tap tombol + untuk membuat pengajuan cuti', style: TextStyle(fontSize: 12, color: AppColors.textHint)),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: _items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) => _buildItemCard(_items[index]),
                        ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PengajuanFormPage(type: 'Cuti'))),
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ),
    );
  }

  Widget _buildItemCard(Map<String, dynamic> item) {
    final leaveType = _leaveTypeLabel(item['leave_type']?.toString());
    final startDate = _formatDate(item['start_date']?.toString());
    final endDate = _formatDate(item['end_date']?.toString());
    final totalDays = item['total_days'];
    final reason = item['reason']?.toString() ?? '-';
    final status = (item['status']?.toString() ?? 'pending').toLowerCase();
    final isPaid = item['is_paid'] == true;

    final dateRange = startDate != '-' && endDate != '-' && startDate != endDate
        ? '$startDate - $endDate'
        : startDate;

    return GestureDetector(
      onTap: () => _showCutiDetail(item),
      child: Container(
        padding: const EdgeInsets.all(14),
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
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.event_busy_rounded, color: Color(0xFFF59E0B), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(leaveType, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: _statusColor(status).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(_statusLabel(status), style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: _statusColor(status))),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(dateRange, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  if (totalDays != null) ...[
                    const SizedBox(height: 2),
                    Text('$totalDays hari', style: const TextStyle(fontSize: 10, color: AppColors.textHint)),
                  ],
                  const SizedBox(height: 3),
                  Text(reason, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (isPaid) ...[
                    const SizedBox(height: 3),
                    const Row(
                      children: [
                        Icon(Icons.payments_rounded, size: 11, color: AppColors.textHint),
                        SizedBox(width: 3),
                        Text('Dibayar', style: TextStyle(fontSize: 9, color: AppColors.textHint)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCutiDetail(Map<String, dynamic> item) {
    final id = item['id']?.toString() ?? '';
    final leaveType = _leaveTypeLabel(item['leave_type']?.toString());
    final startDate = _formatDate(item['start_date']?.toString());
    final endDate = _formatDate(item['end_date']?.toString());
    final totalDays = item['total_days']?.toString();
    final reason = item['reason']?.toString() ?? '-';
    final notes = item['notes']?.toString();
    final status = (item['status']?.toString() ?? 'pending').toLowerCase();
    final isPaid = item['is_paid'] == true;
    final isPending = status == 'pending';
    final statusColor = _statusColor(status);
    final statusLabel = _statusLabel(status);
    final rejectionReason = item['rejection_reason']?.toString() ?? item['rejected_reason']?.toString();

    final dateRange = startDate != '-' && endDate != '-' && startDate != endDate
        ? '$startDate s/d $endDate'
        : startDate;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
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
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.event_busy_rounded, color: Color(0xFFF59E0B), size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          leaveType,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Pengajuan Cuti Karyawan',
                          style: TextStyle(fontSize: 11, color: AppColors.textHint),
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
                      statusLabel,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: statusColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildDetailRow('Periode Cuti', dateRange, icon: Icons.calendar_today_rounded),
                      if (totalDays != null)
                        _buildDetailRow('Durasi', '$totalDays hari kerja', icon: Icons.timer_outlined),
                      _buildDetailRow('Tipe Pembayaran', isPaid ? 'Cuti Berbayar (Paid)' : 'Cuti Tidak Berbayar (Unpaid)', icon: Icons.payments_outlined),
                      _buildDetailRow('Status', statusLabel, icon: Icons.info_outline_rounded, valueColor: statusColor),
                      _buildDetailRow('Alasan Cuti', reason, icon: Icons.notes_rounded),
                      if (notes != null && notes.isNotEmpty)
                        _buildDetailRow('Catatan', notes, icon: Icons.edit_note_rounded),
                      if (rejectionReason != null && rejectionReason.isNotEmpty)
                        _buildDetailRow('Alasan Penolakan', rejectionReason, icon: Icons.cancel_outlined, valueColor: const Color(0xFFEF4444)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (isPending && id.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _handleDeleteCuti(id);
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFEF4444)),
                        label: const Text('Hapus', style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFEF4444)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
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
              ] else ...[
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {IconData? icon, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: AppColors.textHint),
            const SizedBox(width: 6),
          ],
          SizedBox(
            width: 110,
            child: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.textHint)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: valueColor ?? AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteCuti(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Hapus Pengajuan Cuti', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text(
          'Apakah Anda yakin ingin menghapus pengajuan cuti ini? Tindakan ini tidak dapat dibatalkan.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: AppColors.textHint)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Menghapus pengajuan cuti...'), duration: Duration(seconds: 1)),
      );
      final res = await pengajuanService.deleteCuti(id);
      if (!mounted) return;
      if (res.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pengajuan cuti berhasil dihapus'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
        _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message.isNotEmpty ? res.message : 'Gagal menghapus pengajuan cuti'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }
}
