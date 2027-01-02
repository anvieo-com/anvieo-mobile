import 'package:material_ui/material_ui.dart';

import '../../core/services/pengajuan_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/state_panel.dart';
import 'leave_form_page.dart';
import 'models/pengajuan_models.dart';
import 'request_labels.dart';
import 'widgets/request_entry.dart';
import 'widgets/request_list_page.dart';

const _leaveIcon = Icons.event_busy_rounded;
const _leaveColor = Color(0xFFB45309);

/// Jenis cuti dengan sisa kuotanya, lalu pengajuan yang sudah dibuat. Pengajuan
/// baru dimulai dengan memilih jenisnya.
class CutiListPage extends StatefulWidget {
  const CutiListPage({super.key});

  @override
  State<CutiListPage> createState() => _CutiListPageState();
}

class _CutiListPageState extends State<CutiListPage> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _request(LeaveQuota quota) async {
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => LeaveFormPage(quota: quota)),
    );
    // Tab yang dibuka selalu memuat ulang isinya, begitu juga kuota saat kembali.
    if (sent == true && mounted) _tabs.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          tooltip: 'Kembali',
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Daftar Cuti'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: AppColors.border,
          labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          tabs: const [Tab(text: 'Jenis Cuti'), Tab(text: 'Pengajuan Saya')],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _LeaveTypeList(onSelected: _request),
          RequestList(
            icon: _leaveIcon,
            color: _leaveColor,
            emptyTitle: 'Belum ada pengajuan cuti',
            emptyMessage: 'Pilih jenisnya di tab "Jenis Cuti" untuk membuat pengajuan pertama.',
            load: () => pengajuanService.listCuti(page: 1, perPage: 50),
            toEntry: _toEntry,
            delete: pengajuanService.deleteCuti,
          ),
        ],
      ),
    );
  }

  static RequestEntry _toEntry(Map<String, dynamic> item) {
    final label = leaveTypeLabel(item['leave_type']?.toString());
    final start = item['start_date']?.toString();
    final end = item['end_date']?.toString();
    final days = item['total_days'] == null ? null : '${item['total_days']} hari';
    final reason = item['reason']?.toString().trim() ?? '';
    final isPaid = item['is_paid'] == true;
    final isRange = end != null && end.isNotEmpty && end != start;
    return RequestEntry(
      id: item['id']?.toString() ?? '',
      type: label,
      icon: _leaveIcon,
      title: label,
      summary: reason,
      schedule: [requestDateRange(start, end), ?days].join(' • '),
      date: DateTime.tryParse(start ?? ''),
      dateLabel: isRange ? requestDateRange(start, end) : requestFullDate(start),
      reason: reason,
      status: item['status']?.toString() ?? 'pending',
      createdAt: item['created_at']?.toString(),
      updatedAt: item['updated_at']?.toString(),
      rejectionReason: (item['rejection_reason'] ?? item['rejected_reason'])?.toString(),
      note: isPaid ? 'Cuti dibayar' : null,
      noteIcon: Icons.payments_outlined,
      facts: [
        if (isRange) ...[
          (Icons.first_page_rounded, 'Mulai', requestFullDate(start)),
          (Icons.last_page_rounded, 'Sampai', requestFullDate(end)),
        ],
        (Icons.timelapse_rounded, 'Lama', days),
        (Icons.payments_outlined, 'Pembayaran', isPaid ? 'Dibayar' : 'Tidak dibayar'),
        (Icons.notes_rounded, 'Catatan', item['notes']?.toString()),
      ],
    );
  }
}

/// Jenis cuti yang menjadi hak karyawan beserta sisa kuotanya tahun ini.
class _LeaveTypeList extends StatefulWidget {
  const _LeaveTypeList({required this.onSelected});

  final ValueChanged<LeaveQuota> onSelected;

  @override
  State<_LeaveTypeList> createState() => _LeaveTypeListState();
}

class _LeaveTypeListState extends State<_LeaveTypeList> {
  List<LeaveQuota> _quotas = const [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _reload() {
    setState(() => _isLoading = true);
    _load();
  }

  Future<void> _load() async {
    final year = DateTime.now().year;
    final result = await pengajuanService.getLeaveTypes(year: year);
    if (!mounted) return;
    final data = result.data;
    setState(() {
      _isLoading = false;
      if (!result.success || data is! List) {
        _error = result.message.isNotEmpty ? result.message : 'Periksa koneksi internet, lalu coba lagi.';
        return;
      }
      _error = null;
      final quotas = [
        for (final item in data.whereType<Map>()) LeaveQuota.fromJson(Map<String, dynamic>.from(item), year: year),
      ];
      // Yang masih bisa diajukan di atas; urutan dari server dipertahankan.
      _quotas = [...quotas.where((q) => q.canRequest), ...quotas.where((q) => !q.canRequest)];
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    final error = _error;
    if (error != null || _quotas.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: StatePanel(
            icon: error != null ? Icons.cloud_off_rounded : _leaveIcon,
            title: error != null ? 'Data belum bisa dimuat' : 'Belum ada jenis cuti',
            message: error ?? 'HR belum mengaktifkan jenis cuti di portal.',
            onRetry: _reload,
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.primary,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _quotas.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, index) {
          final quota = _quotas[index];
          return _LeaveTypeCard(
            quota: quota,
            onTap: quota.canRequest ? () => widget.onSelected(quota) : null,
          );
        },
      ),
    );
  }
}

/// Tanpa [onTap] jenisnya tidak bisa diajukan dan alasannya tertulis di kartu.
class _LeaveTypeCard extends StatelessWidget {
  const _LeaveTypeCard({required this.quota, required this.onTap});

  final LeaveQuota quota;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final description = quota.description ?? '';
    return Material(
      color: enabled ? AppColors.surface : AppColors.divider,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          quota.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: enabled ? AppColors.textPrimary : AppColors.textSecondary,
                          ),
                        ),
                        if (description.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (enabled) ...[
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Sisa', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        Text(
                          '${quota.remaining} hari',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.primary),
                        ),
                      ],
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textHint),
                  ] else
                    Text(
                      quota.blockedReason != null
                          ? 'Belum bisa'
                          : quota.isUnset
                          ? 'Belum diatur'
                          : 'Habis',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: quota.isUnset || quota.blockedReason != null
                            ? AppColors.textSecondary
                            : AppColors.error,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (quota.isUnset || quota.blockedReason != null)
                Text(
                  quota.blockedReason ?? 'Kuotanya belum diisi HR, jadi belum bisa diajukan.',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                )
              else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: ((quota.used + quota.pending) / quota.total).clamp(0, 1).toDouble(),
                    minHeight: 6,
                    backgroundColor: AppColors.border,
                    color: enabled ? AppColors.accent : AppColors.error,
                  ),
                ),
                const SizedBox(height: 8),
                Text(leaveUsage(quota), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
