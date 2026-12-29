import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_colors.dart';

class InboxPage extends StatelessWidget {
  const InboxPage({super.key});

  static const _messages = [
    {
      'title': 'Pengajuan Cuti Disetujui',
      'body': 'Pengajuan cuti tahunan Anda untuk tanggal 15-17 Agustus 2026 telah disetujui oleh atasan.',
      'time': '10 menit lalu',
      'read': false,
      'category': 'Pengajuan',
      'icon': Icons.check_circle_rounded,
      'color': Color(0xFF22C55E),
    },
    {
      'title': 'Slip Gaji Juli 2026',
      'body': 'Slip gaji bulan Juli 2026 sudah tersedia. Silakan cek di menu Slip Gaji.',
      'time': '2 jam lalu',
      'read': false,
      'category': 'Keuangan',
      'icon': Icons.receipt_long_rounded,
      'color': Color(0xFF3B82F6),
    },
    {
      'title': 'Pengingat Absen',
      'body': 'Jangan lupa untuk melakukan absen pulang hari ini sebelum pukul 17:00 WIB.',
      'time': '5 jam lalu',
      'read': true,
      'category': 'Absensi',
      'icon': Icons.access_time_rounded,
      'color': Color(0xFFF59E0B),
    },
    {
      'title': 'Update Kebijakan Perusahaan',
      'body': 'Terdapat pembaruan kebijakan perusahaan terkait WFH. Silakan baca informasi selengkapnya.',
      'time': '1 hari lalu',
      'read': true,
      'category': 'Info',
      'icon': Icons.info_outline_rounded,
      'color': Color(0xFF8B5CF6),
    },
    {
      'title': 'Pengajuan Lembur Ditolak',
      'body': 'Pengajuan lembur tanggal 10 Agustus 2026 ditolak. Silakan hubungi atasan untuk info lebih lanjut.',
      'time': '2 hari lalu',
      'read': true,
      'category': 'Pengajuan',
      'icon': Icons.cancel_rounded,
      'color': Color(0xFFEF4444),
    },
    {
      'title': 'Selamat Ulang Tahun!',
      'body': 'Manajemen ANVIEO mengucapkan selamat ulang tahun. Semoga sehat dan sukses selalu.',
      'time': '3 hari lalu',
      'read': true,
      'category': 'Lainnya',
      'icon': Icons.celebration_rounded,
      'color': Color(0xFFEC4899),
    },
  ];

  @override
  Widget build(BuildContext context) {
    final unread = _messages.where((m) => m['read'] == false).length;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  if (Navigator.canPop(context)) ...[
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                  const Text('Inbox', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                  const SizedBox(width: 8),
                  if (unread > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(20)),
                      child: Text('$unread baru', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return _inboxCard(msg);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inboxCard(Map<String, dynamic> msg) {
    final isRead = msg['read'] as bool;
    final color = msg['color'] as Color;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isRead ? AppColors.border.withValues(alpha: 0.5) : color.withValues(alpha: 0.3)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isRead ? 0.02 : 0.04), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
              child: Icon(msg['icon'] as IconData, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          msg['title'] as String,
                          style: TextStyle(fontSize: 12, fontWeight: isRead ? FontWeight.w600 : FontWeight.w700, color: AppColors.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isRead)
                        Container(
                          width: 7, height: 7,
                          margin: const EdgeInsets.only(left: 6),
                          decoration: const BoxDecoration(color: AppColors.error, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(msg['body'] as String, style: const TextStyle(fontSize: 10, color: AppColors.textSecondary, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                        child: Text(msg['category'] as String, style: TextStyle(fontSize: 8, fontWeight: FontWeight.w600, color: color)),
                      ),
                      const Spacer(),
                      Text(msg['time'] as String, style: const TextStyle(fontSize: 9, color: AppColors.textHint)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
