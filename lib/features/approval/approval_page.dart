import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/api/api_models.dart';
import '../../core/services/approval_service.dart';
import '../../core/theme/app_colors.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

String _date(DateTime? d) => d == null ? '-' : '${d.day} ${_months[d.month - 1]} ${d.year}';

String _period(ApprovalItem item) {
  final range = item.end == null || item.end == item.start ? _date(item.start) : '${_date(item.start)} – ${_date(item.end)}';
  final hours = [item.startTime, item.endTime].whereType<String>().join('–');
  return [
    range,
    if (item.totalDays != null) '${item.totalDays} hari kerja',
    if (hours.isNotEmpty) hours,
  ].join(' · ');
}

/// Cuti dan ijin bawahan yang menunggu keputusan pengguna ini.
class ApprovalPage extends StatefulWidget {
  const ApprovalPage({super.key});

  @override
  State<ApprovalPage> createState() => _ApprovalPageState();
}

class _ApprovalPageState extends State<ApprovalPage> {
  List<ApprovalItem>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await approvalService.list();
    if (!mounted) return;
    setState(() {
      _error = res.success ? null : res.message;
      if (res.success) _items = res.data;
    });
  }

  Future<void> _open(ApprovalItem item) async {
    final result = await showModalBottomSheet<ApiResponse<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => ApprovalSheet(item: item),
    );
    if (!mounted || result == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(result.message)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          tooltip: 'Kembali',
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Persetujuan'),
      ),
      body: items == null && _error == null
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.primary,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  if (_error != null)
                    _Notice(icon: Icons.error_outline_rounded, text: _error!, action: 'Coba lagi', onAction: _load)
                  else if (items!.isEmpty)
                    const _Notice(icon: Icons.task_alt_rounded, text: 'Tidak ada pengajuan yang menunggu keputusan Anda.')
                  else
                    for (final item in items) _card(item),
                ],
              ),
            ),
    );
  }

  Widget _card(ApprovalItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: AppColors.border.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(item),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  item.isLeave ? Icons.event_busy_rounded : Icons.assignment_rounded,
                  color: AppColors.primary,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.employeeName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                      const SizedBox(height: 2),
                      Text('${item.isLeave ? 'Cuti' : 'Ijin'}: ${item.title}', style: const TextStyle(fontSize: 12, color: AppColors.textPrimary)),
                      const SizedBox(height: 2),
                      Text(_period(item), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  const _Notice({required this.icon, required this.text, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.sizeOf(context).height * 0.22),
      child: Column(
        children: [
          Icon(icon, size: 44, color: AppColors.textHint),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// Rincian satu pengajuan dengan tombol keputusan. Ditutup dengan jawaban server bila sudah
/// diputuskan, atau bila pengajuannya ternyata tidak lagi menunggu.
class ApprovalSheet extends StatefulWidget {
  final ApprovalItem item;

  const ApprovalSheet({super.key, required this.item});

  @override
  State<ApprovalSheet> createState() => _ApprovalSheetState();
}

class _ApprovalSheetState extends State<ApprovalSheet> {
  bool _sending = false;
  bool _loadingAttachment = false;
  String? _error;
  Uint8List? _image;

  Future<void> _decide(bool approve) async {
    if (!approve && !await _confirmReject()) return;
    if (!mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final res = await approvalService.decide(widget.item, approve: approve);
    if (!mounted) return;
    // 403/409: sudah diputuskan orang lain atau haknya berubah, jadi daftarnya yang perlu disegarkan.
    if (res.success || res.code == 403 || res.code == 409) {
      Navigator.pop(context, res);
      return;
    }
    setState(() {
      _sending = false;
      _error = res.message;
    });
  }

  Future<bool> _confirmReject() async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tolak pengajuan ini?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: Text('${widget.item.employeeName} harus mengajukan ulang bila ditolak.', style: const TextStyle(fontSize: 13)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tolak pengajuan', style: TextStyle(color: AppColors.error)),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _showAttachment() async {
    setState(() => _loadingAttachment = true);
    final res = await approvalService.attachment(widget.item);
    if (!mounted) return;
    Uint8List? image;
    try {
      final bytes = base64Decode((res.data ?? '').split(',').last.replaceAll(RegExp(r'\s+'), ''));
      if (bytes.isNotEmpty) image = bytes;
    } on FormatException {
      image = null; // alamat berkas, bukan gambar
    }
    setState(() {
      _loadingAttachment = false;
      _image = image;
      _error = !res.success
          ? res.message
          : image == null
              ? 'Lampiran ini hanya bisa dibuka di portal.'
              : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return PopScope(
      canPop: !_sending,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.employeeName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                    if (item.empNumber.isNotEmpty) Text('NIK ${item.empNumber}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    const SizedBox(height: 16),
                    _row(item.isLeave ? 'Cuti' : 'Ijin', item.title),
                    _row('Waktu', _period(item)),
                    _row('Alasan', item.reason.isEmpty ? '-' : item.reason),
                    if (item.step != null) _row('Persetujuan', 'Langkah ${item.step} dari ${item.totalSteps}'),
                    if (_image != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          _image!,
                          semanticLabel: 'Lampiran pengajuan',
                          errorBuilder: (_, _, _) => const Text('Lampiran ini hanya bisa dibuka di portal.', style: TextStyle(fontSize: 12)),
                        ),
                      )
                    else if (item.hasAttachment)
                      TextButton.icon(
                        onPressed: _loadingAttachment || _sending ? null : _showAttachment,
                        icon: const Icon(Icons.attach_file_rounded, size: 18),
                        label: Text(_loadingAttachment ? 'Memuat lampiran...' : 'Lihat lampiran'),
                      ),
                  ],
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(_error!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.error)),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _sending ? null : () => _decide(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text('Tolak'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _sending ? null : () => _decide(true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: Text(_sending ? 'Mengirim...' : 'Setujui'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 14, color: AppColors.textPrimary, height: 1.4)),
        ],
      ),
    );
  }
}
