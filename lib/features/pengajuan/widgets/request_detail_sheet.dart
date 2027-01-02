import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/location_preview.dart';
import '../request_labels.dart';
import 'request_entry.dart';

const _sectionTitle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrimary);
const _caption = TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4);

/// Pilihan pengguna saat lembar detail ditutup lewat tombolnya.
enum RequestAction { edit, delete }

/// Isi lengkap satu pengajuan: keputusan, rincian, alasan, foto bukti, lokasi,
/// dan riwayatnya. Menutup dengan [RequestAction] bila pengguna mengubah atau menghapus.
class RequestDetailSheet extends StatelessWidget {
  const RequestDetailSheet({super.key, required this.entry, required this.color});

  final RequestEntry entry;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final loadPhoto = entry.loadPhoto;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: _header()),
          const Divider(height: 1, color: AppColors.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _decision(),
                  const SizedBox(height: 20),
                  const Text('Rincian', style: _sectionTitle),
                  const SizedBox(height: 4),
                  _fact(Icons.calendar_today_rounded, 'Tanggal', entry.dateLabel),
                  for (final (icon, label, value) in entry.facts)
                    if (value != null && value.trim().isNotEmpty) _fact(icon, label, value),
                  const SizedBox(height: 16),
                  const Text('Alasan', style: _sectionTitle),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      entry.reason.isEmpty ? 'Tidak ada alasan yang ditulis.' : entry.reason,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: entry.reason.isEmpty ? AppColors.textSecondary : AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (loadPhoto != null) ...[
                    const SizedBox(height: 20),
                    const Text('Foto bukti', style: _sectionTitle),
                    const SizedBox(height: 8),
                    _EvidencePhoto(load: loadPhoto),
                  ],
                  if (entry.location case final location?) ...[
                    const SizedBox(height: 20),
                    const Text('Lokasi saat mengajukan', style: _sectionTitle),
                    const SizedBox(height: 8),
                    LocationPreview(location),
                  ],
                  const SizedBox(height: 20),
                  const Text('Riwayat', style: _sectionTitle),
                  const SizedBox(height: 12),
                  ..._history(),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: entry.isPending && entry.id.isNotEmpty
                ? Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.pop(context, RequestAction.delete),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: const Text('Hapus'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.error,
                            side: const BorderSide(color: AppColors.error),
                          ),
                        ),
                      ),
                      if (entry.onEdit != null) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => Navigator.pop(context, RequestAction.edit),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Ubah'),
                          ),
                        ),
                      ],
                    ],
                  )
                : OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(entry.icon, color: color, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.type,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              if (requestTimestamp(entry.createdAt) case final sent?) ...[
                const SizedBox(height: 2),
                Text('Diajukan $sent', style: _caption),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Keputusan terakhir dan artinya bagi karyawan.
  Widget _decision() {
    final state = entry.state;
    final rejection = entry.rejectionReason?.trim() ?? '';
    final by = entry.decidedBy?.trim() ?? '';
    final when = requestTimestamp(entry.decidedAt);
    final (title, message) = switch (state) {
      RequestState.pending => (
          'Menunggu persetujuan',
          entry.onEdit != null
              ? 'Selama belum diputuskan, Anda masih bisa mengubah atau menghapusnya.'
              : 'Selama belum diputuskan, Anda masih bisa menghapusnya.',
        ),
      RequestState.approved => (
          by.isEmpty ? 'Pengajuan disetujui' : 'Disetujui oleh $by',
          'Pengajuan ini berlaku untuk tanggal di bawah.',
        ),
      RequestState.rejected => (
          by.isEmpty ? 'Pengajuan ditolak' : 'Ditolak oleh $by',
          rejection.isNotEmpty ? 'Alasan: $rejection' : 'Hubungi atasan atau HR bila perlu penjelasan.',
        ),
      RequestState.cancelled => ('Pengajuan dibatalkan', 'Pengajuan ini tidak berlaku lagi.'),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: state.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(state.icon, size: 22, color: state.color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: state.color)),
                if (!entry.isPending && when != null) ...[const SizedBox(height: 2), Text(when, style: _caption)],
                const SizedBox(height: 4),
                Text(message, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _fact(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _history() {
    final state = entry.state;
    final sent = requestTimestamp(entry.createdAt);
    // Pengajuan lama tidak punya waktu keputusan, hanya kapan datanya terakhir berubah.
    final decided = requestTimestamp(entry.decidedAt);
    final changed = requestTimestamp(entry.updatedAt);
    return [
      _step(
        color: const Color(0xFF15803D),
        icon: Icons.check_rounded,
        title: 'Pengajuan dikirim',
        detail: sent ?? 'Waktunya tidak tercatat',
        isLast: false,
      ),
      _step(
        color: state.color,
        icon: state.icon,
        title: entry.isPending ? 'Menunggu keputusan' : state.label,
        detail: entry.isPending
            ? 'Statusnya berubah di sini setelah diputuskan.'
            : decided ?? (changed == null ? null : 'Terakhir diperbarui $changed'),
        isLast: true,
      ),
    ];
  }

  Widget _step({
    required Color color,
    required IconData icon,
    required String title,
    required String? detail,
    required bool isLast,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: Icon(icon, size: 15, color: color),
              ),
              if (!isLast) Expanded(child: Container(width: 2, color: AppColors.border)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: isLast ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  if (detail != null) ...[const SizedBox(height: 2), Text(detail, style: _caption)],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Foto bukti dimuat saat detail dibuka; ketuk untuk memperbesarnya.
class _EvidencePhoto extends StatefulWidget {
  const _EvidencePhoto({required this.load});

  final Future<Uint8List?> Function() load;

  @override
  State<_EvidencePhoto> createState() => _EvidencePhotoState();
}

class _EvidencePhotoState extends State<_EvidencePhoto> {
  late Future<Uint8List?> _photo = widget.load();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 200,
        color: AppColors.divider,
        child: FutureBuilder(
          future: _photo,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator(color: AppColors.primary));
            }
            final bytes = snapshot.data;
            if (bytes == null) return _failed();
            return Semantics(
              button: true,
              label: 'Perbesar foto bukti',
              child: GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _PhotoViewer(bytes)),
                ),
                child: Image.memory(
                  bytes,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _failed(),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _failed() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Foto belum bisa dimuat', style: _caption),
          TextButton(
            onPressed: () => setState(() {
              _photo = widget.load();
            }),
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer(this.bytes);

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Tutup',
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(child: InteractiveViewer(maxScale: 5, child: Image.memory(bytes))),
    );
  }
}
