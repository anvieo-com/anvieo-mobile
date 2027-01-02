import 'dart:typed_data';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../request_labels.dart';

/// Keadaan pengajuan beserta tulisan, warna, dan ikonnya.
enum RequestState {
  pending('Menunggu', Color(0xFFB45309), Icons.hourglass_top_rounded),
  approved('Disetujui', Color(0xFF15803D), Icons.check_circle_rounded),
  rejected('Ditolak', Color(0xFFB91C1C), Icons.cancel_rounded),
  cancelled('Dibatalkan', AppColors.textSecondary, Icons.block_rounded);

  const RequestState(this.label, this.color, this.icon);

  final String label;
  final Color color;
  final IconData icon;

  static RequestState of(String status) => switch (status.toLowerCase()) {
        'approved' => approved,
        'rejected' => rejected,
        'cancelled' || 'canceled' => cancelled,
        _ => pending,
      };
}

/// Satu pengajuan yang siap ditampilkan di daftar dan lembar detailnya.
class RequestEntry {
  const RequestEntry({
    required this.id,
    required this.type,
    required this.icon,
    required this.title,
    required this.date,
    required this.dateLabel,
    required this.reason,
    required this.status,
    this.schedule = '',
    this.summary,
    this.facts = const [],
    this.createdAt,
    this.updatedAt,
    this.decidedAt,
    this.decidedBy,
    this.rejectionReason,
    this.note,
    this.noteIcon,
    this.loadPhoto,
    this.location,
    this.onEdit,
  });

  final String id;

  /// Jenis pengajuan, mis. "Pulang Cepat", dan ikonnya di lembar detail.
  final String type;
  final IconData icon;

  /// Judul kartu, lalu jam atau rentang tanggal, lalu isi ringkasnya.
  final String title;
  final String schedule;
  final String? summary;

  /// Tanggal mulai untuk ubin tanggal; null bila server tidak mengirimnya.
  final DateTime? date;

  /// Tanggal lengkap di lembar detail.
  final String dateLabel;
  final String reason;
  final String status;

  /// Baris rincian di lembar detail: ikon, label, isi. Yang kosong dilewati.
  final List<(IconData, String, String?)> facts;
  final String? createdAt;
  final String? updatedAt;

  /// Keputusan; kosong untuk pengajuan yang diputuskan sebelum portal mencatatnya.
  final String? decidedAt;
  final String? decidedBy;
  final String? rejectionReason;

  /// Keterangan kecil di bawah kartu, mis. "Ada bukti foto".
  final String? note;
  final IconData? noteIcon;

  /// Terisi hanya bila ada foto bukti. Hasil null berarti fotonya gagal dimuat.
  final Future<Uint8List?> Function()? loadPhoto;

  /// Lokasi HP saat mengajukan.
  final LatLng? location;

  /// Membuka formulir ubah; hasilnya true bila tersimpan. Null bila tidak bisa diubah.
  final Future<bool?> Function(BuildContext context)? onEdit;

  RequestState get state => RequestState.of(status);
  bool get isPending => state == RequestState.pending;
  String get monthLabel => date == null ? 'Tanpa tanggal' : requestMonthYear(date!);
}
