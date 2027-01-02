import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../request_labels.dart';
import 'request_entry.dart';

/// Kartu satu pengajuan: ubin tanggal, jenis, jam, alasan singkat, dan status.
class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.entry, required this.onTap});

  final RequestEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final summary = entry.summary ?? '';
    // Lamanya menunggu hanya penting selama belum diputuskan.
    final sent = entry.isPending ? requestAge(entry.createdAt) : null;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: entry.isPending ? RequestState.pending.color.withValues(alpha: 0.35) : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DateTile(entry.date),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            entry.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        RequestStatusBadge(entry.state),
                      ],
                    ),
                    if (entry.schedule.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        entry.schedule,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.accent),
                      ),
                    ],
                    if (summary.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                      ),
                    ],
                    if (sent != null || entry.note != null) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          if (sent != null) _hint(Icons.schedule_rounded, 'Diajukan $sent'),
                          if (entry.note case final note?) _hint(entry.noteIcon, note),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hint(IconData? icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary))),
      ],
    );
  }
}

/// Ubin tanggal biru tua, sama dengan kartu Perizinan di beranda.
class _DateTile extends StatelessWidget {
  const _DateTile(this.date);

  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    final date = this.date;
    final faded = Colors.white.withValues(alpha: 0.8);
    return Semantics(
      label: date == null ? 'Tanpa tanggal' : requestFullDate(date.toIso8601String()),
      excludeSemantics: true,
      child: Container(
        width: 52,
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.primary, AppColors.primaryLight],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: date == null
              ? Icon(Icons.event_rounded, color: faded, size: 24)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      requestDayName(date).substring(0, 3),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: faded, height: 1.2),
                    ),
                    Text(
                      '${date.day}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                    Text(
                      requestMonthShort(date),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: faded, height: 1.2),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class RequestStatusBadge extends StatelessWidget {
  const RequestStatusBadge(this.state, {super.key});

  final RequestState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(
        color: state.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(state.icon, size: 13, color: state.color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              state.label,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: state.color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Jumlah pengajuan satu tahun menurut tanggalnya. Tahun berjalan, atau tahun
/// terakhir yang punya pengajuan supaya awal tahun tidak berisi nol semua.
class RequestSummary extends StatelessWidget {
  const RequestSummary({super.key, required this.entries});

  final List<RequestEntry> entries;

  @override
  Widget build(BuildContext context) {
    final years = [for (final entry in entries) ?entry.date?.year];
    if (years.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now().year;
    final year = years.contains(now) ? now : years.reduce((a, b) => a > b ? a : b);
    final ofYear = entries.where((entry) => entry.date?.year == year);
    int count(RequestState state) => ofYear.where((entry) => entry.state == state).length;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ringkasan $year',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _figure(ofYear.length, 'Diajukan', AppColors.textPrimary),
                const VerticalDivider(width: 1, color: AppColors.border),
                _figure(count(RequestState.approved), 'Disetujui', RequestState.approved.color),
                const VerticalDivider(width: 1, color: AppColors.border),
                _figure(count(RequestState.rejected), 'Ditolak', RequestState.rejected.color),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _figure(int value, String label, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text('$value', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Saringan status di atas daftar.
class RequestStatusFilter extends StatelessWidget {
  const RequestStatusFilter({super.key, required this.entries, required this.selected, required this.onSelected});

  final List<RequestEntry> entries;

  /// Null berarti semua status.
  final RequestState? selected;
  final ValueChanged<RequestState?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Row(
        children: [
          _chip(null, 'Semua'),
          for (final state in RequestState.values)
            // Pembatalan jarang terjadi, jadi hanya muncul bila ada.
            if (state != RequestState.cancelled || entries.any((entry) => entry.state == state)) ...[
              const SizedBox(width: 6),
              _chip(state, state.label),
            ],
        ],
      ),
    );
  }

  Widget _chip(RequestState? state, String label) {
    final active = state == selected;
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? AppColors.primary : AppColors.surface,
        shape: StadiumBorder(side: BorderSide(color: active ? AppColors.primary : AppColors.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelected(state),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            // Lebarnya mengikuti tulisan, tingginya tetap 40.
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
