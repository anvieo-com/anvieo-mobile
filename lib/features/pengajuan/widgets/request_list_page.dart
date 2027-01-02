import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/state_panel.dart';
import '../pengajuan_form_page.dart';
import 'request_card.dart';
import 'request_detail_sheet.dart';
import 'request_entry.dart';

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

  /// Null berarti semua status.
  RequestState? _filter;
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
        slivers: [
          if (_error == null && _entries.isNotEmpty) ...[
            SliverToBoxAdapter(child: RequestSummary(entries: _entries)),
            SliverToBoxAdapter(
              child: RequestStatusFilter(
                entries: _entries,
                selected: _filter,
                onSelected: (value) => setState(() => _filter = value),
              ),
            ),
          ],
          _content(),
        ],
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
    final filter = _filter;
    final matching = _entries.where((entry) => filter == null || entry.state == filter);
    // Yang belum diputuskan di atas; sisanya tetap menurut tanggal dari server.
    final shown = [...matching.where((entry) => entry.isPending), ...matching.where((entry) => !entry.isPending)];
    String heading(RequestEntry entry) => entry.isPending ? 'Menunggu keputusan' : entry.monthLabel;
    if (shown.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: StatePanel(
          icon: filter!.icon,
          title: 'Tidak ada yang ${filter.label.toLowerCase()}',
          message: 'Pilih "Semua" untuk melihat pengajuan lainnya.',
        ),
      );
    }
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, widget.bottomPadding),
      sliver: SliverList.builder(
        itemCount: shown.length,
        itemBuilder: (_, index) {
          final entry = shown[index];
          final startsGroup = index == 0 || heading(shown[index - 1]) != heading(entry);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (startsGroup)
                Padding(
                  padding: EdgeInsets.fromLTRB(2, index == 0 ? 8 : 12, 2, 10),
                  child: Text(
                    heading(entry),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
                  ),
                ),
              RequestCard(entry: entry, onTap: () => _showDetail(entry)),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showDetail(RequestEntry entry) async {
    final action = await showModalBottomSheet<RequestAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => RequestDetailSheet(entry: entry, color: widget.color),
    );
    if (!mounted) return;
    switch (action) {
      case RequestAction.edit:
        if (await entry.onEdit?.call(context) == true) await reload();
      case RequestAction.delete:
        await _delete(entry);
      case null:
        break;
    }
  }

  Future<void> _delete(RequestEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Hapus pengajuan?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
          '${entry.type}, ${entry.dateLabel}. Pengajuan yang dihapus tidak bisa dikembalikan.',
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

