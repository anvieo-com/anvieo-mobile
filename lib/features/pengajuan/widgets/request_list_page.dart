import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/state_panel.dart';
import '../pengajuan_form_page.dart';

/// Satu pengajuan yang siap ditampilkan di daftar dan lembar detailnya.
class RequestEntry {
  const RequestEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.reason,
    required this.status,
    required this.details,
    this.note,
    this.noteIcon,
  });

  final String id;
  final String title;
  final String subtitle;
  final String reason;
  final String status;

  /// Baris lembar detail di bawah judul, tanggal, dan status. Isi yang kosong
  /// tidak ditampilkan.
  final List<(String, String?)> details;

  /// Keterangan kecil di bawah kartu, mis. "Ada bukti foto".
  final String? note;
  final IconData? noteIcon;

  bool get isPending => status.toLowerCase() == 'pending';
}

/// Halaman daftar pengajuan (Ijin, Dinas) dengan tombol membuat pengajuan baru.
class RequestListPage extends StatefulWidget {
  const RequestListPage({
    super.key,
    required this.title,
    required this.formType,
    required this.icon,
    required this.color,
    required this.load,
    required this.toEntry,
    required this.delete,
  });

  final String title;

  /// Jenis formulir yang dibuka tombol ajukan, sekaligus sebutan pengajuannya.
  final String formType;
  final IconData icon;
  final Color color;
  final Future<ApiResponse> Function() load;

  /// Null berarti baris itu tidak termasuk daftar ini.
  final RequestEntry? Function(Map<String, dynamic> item) toEntry;
  final Future<ApiResponse> Function(String id) delete;

  @override
  State<RequestListPage> createState() => _RequestListPageState();
}

class _RequestListPageState extends State<RequestListPage> {
  final _list = GlobalKey<RequestListState>();

  Future<void> _create() async {
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PengajuanFormPage(type: widget.formType)),
    );
    if (sent == true) await _list.currentState?.reload();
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
        title: Text(widget.title),
      ),
      body: RequestList(
        key: _list,
        icon: widget.icon,
        color: widget.color,
        emptyTitle: 'Belum ada pengajuan ${widget.formType.toLowerCase()}',
        emptyMessage: 'Ketuk "Ajukan ${widget.formType}" untuk membuat pengajuan pertama.',
        // Ruang bawah supaya kartu terakhir tidak tertutup tombol ajukan.
        bottomPadding: 112,
        load: widget.load,
        toEntry: widget.toEntry,
        delete: widget.delete,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: Text(
          'Ajukan ${widget.formType}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Isi daftar pengajuan: muat, tarik untuk segarkan, detail, dan hapus selama
/// masih menunggu.
class RequestList extends StatefulWidget {
  const RequestList({
    super.key,
    required this.icon,
    required this.color,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.load,
    required this.toEntry,
    required this.delete,
    this.bottomPadding = 24,
  });

  final IconData icon;
  final Color color;
  final String emptyTitle;
  final String emptyMessage;
  final double bottomPadding;
  final Future<ApiResponse> Function() load;

  /// Null berarti baris itu tidak termasuk daftar ini.
  final RequestEntry? Function(Map<String, dynamic> item) toEntry;
  final Future<ApiResponse> Function(String id) delete;

  @override
  State<RequestList> createState() => RequestListState();
}

class RequestListState extends State<RequestList> {
  List<RequestEntry> _entries = const [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final result = await widget.load();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (result.success && result.data is Map) {
        final items = (result.data as Map)['items'] as List? ?? const [];
        _error = null;
        _entries = [
          for (final item in items.whereType<Map>())
            ?widget.toEntry(Map<String, dynamic>.from(item)),
        ];
      } else {
        _error = result.message.isNotEmpty ? result.message : 'Periksa koneksi internet, lalu coba lagi.';
      }
    });
  }

  void _retry() {
    setState(() => _isLoading = true);
    reload();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.primary));
    }
    return RefreshIndicator(
      onRefresh: reload,
      color: AppColors.primary,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [_content()],
      ),
    );
  }

  Widget _content() {
    if (_error case final error?) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: StatePanel(
          icon: Icons.cloud_off_rounded,
          title: 'Data belum bisa dimuat',
          message: error,
          onRetry: _retry,
        ),
      );
    }
    if (_entries.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: StatePanel(
          icon: widget.icon,
          title: widget.emptyTitle,
          message: widget.emptyMessage,
        ),
      );
    }
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, widget.bottomPadding),
      sliver: SliverList.separated(
        itemCount: _entries.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, index) => _RequestCard(
          entry: _entries[index],
          icon: widget.icon,
          color: widget.color,
          onTap: () => _showDetail(_entries[index]),
        ),
      ),
    );
  }

  Future<void> _showDetail(RequestEntry entry) async {
    final wantsDelete = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _RequestDetail(entry: entry, icon: widget.icon, color: widget.color),
    );
    if (wantsDelete == true && mounted) await _delete(entry);
  }

  Future<void> _delete(RequestEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Hapus pengajuan?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
          '${entry.title}, ${entry.subtitle}. Pengajuan yang dihapus tidak bisa dikembalikan.',
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final result = await widget.delete(entry.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.success
              ? 'Pengajuan dihapus'
              : (result.message.isNotEmpty ? result.message : 'Pengajuan gagal dihapus'),
        ),
        backgroundColor: result.success ? AppColors.success : AppColors.error,
      ),
    );
    if (result.success) await reload();
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.entry, required this.icon, required this.color, required this.onTap});

  final RequestEntry entry;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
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
              _RequestHeader(entry: entry, icon: icon, color: color),
              const SizedBox(height: 12),
              Text(
                entry.reason,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, height: 1.4),
              ),
              if (entry.note case final note?) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(entry.noteIcon, size: 14, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Text(note, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Ikon, judul, tanggal, dan status; sama di kartu dan di lembar detail.
class _RequestHeader extends StatelessWidget {
  const _RequestHeader({required this.entry, required this.icon, required this.color});

  final RequestEntry entry;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(entry.subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _StatusBadge(entry.status),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge(this.status);

  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status.toLowerCase()) {
      'approved' => ('Disetujui', const Color(0xFF15803D)),
      'rejected' => ('Ditolak', const Color(0xFFB91C1C)),
      'cancelled' || 'canceled' => ('Dibatalkan', AppColors.textSecondary),
      _ => ('Menunggu', const Color(0xFFB45309)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

/// Menutup dengan `true` bila pengguna memilih Hapus.
class _RequestDetail extends StatelessWidget {
  const _RequestDetail({required this.entry, required this.icon, required this.color});

  final RequestEntry entry;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _RequestHeader(entry: entry, icon: icon, color: color),
            const SizedBox(height: 16),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (label, value) in entry.details)
                      if (value != null && value.isNotEmpty) _row(label, value),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (entry.isPending && entry.id.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Hapus Pengajuan'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error,
                  side: const BorderSide(color: AppColors.error),
                ),
              )
            else
              OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
