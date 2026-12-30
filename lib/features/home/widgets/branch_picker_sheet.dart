import 'package:material_ui/material_ui.dart';

import '../../../core/services/branch_service.dart';
import '../../../core/theme/app_colors.dart';

/// Lembar pilihan wilayah. Mengembalikan akses terbaru bila wilayah diganti.
class BranchPickerSheet extends StatefulWidget {
  final BranchAccess access;

  /// Karyawan sudah absen masuk dan belum pulang.
  final bool hasOpenAttendance;

  const BranchPickerSheet({super.key, required this.access, this.hasOpenAttendance = false});

  static Future<BranchAccess?> show(
    BuildContext context, {
    required BranchAccess access,
    bool hasOpenAttendance = false,
  }) {
    return showModalBottomSheet<BranchAccess>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => BranchPickerSheet(access: access, hasOpenAttendance: hasOpenAttendance),
    );
  }

  @override
  State<BranchPickerSheet> createState() => _BranchPickerSheetState();
}

class _BranchPickerSheetState extends State<BranchPickerSheet> {
  late BranchAccess _access = widget.access;
  String? _switchingId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// Akses bisa baru diubah admin. Bila gagal, daftar tersimpan tetap dipakai
  /// dan server tetap memeriksa haknya saat wilayah dipilih.
  Future<void> _refresh() async {
    final res = await branchService.refresh();
    if (mounted && _switchingId == null && res.success) setState(() => _access = res.data!);
  }

  Future<void> _select(WorkBranch branch) async {
    if (branch.id == _access.activeId) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _switchingId = branch.id;
      _error = null;
    });
    final res = await branchService.switchTo(branch.id);
    if (!mounted) return;
    if (res.success) {
      Navigator.pop(context, res.data);
      return;
    }
    setState(() {
      _switchingId = null;
      _error = res.message;
    });
    // Ditolak karena aksesnya dicabut: tampilkan daftar yang berlaku sekarang.
    if (res.code == 403) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final role = _access.roleNama ?? '';
    return PopScope(
      canPop: _switchingId == null,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pilih Wilayah',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    role.isEmpty ? 'Lokasi absen mengikuti wilayah aktif.' : 'Role: $role. Lokasi absen mengikuti wilayah aktif.',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  if (widget.hasOpenAttendance)
                    const _Note(
                      icon: Icons.schedule_rounded,
                      color: AppColors.accent,
                      text: 'Anda belum absen pulang. Absen pulang tetap di tempat Anda masuk.',
                    ),
                  if (_error != null)
                    _Note(icon: Icons.error_outline_rounded, color: AppColors.error, text: _error!),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewPaddingOf(context).bottom),
                itemCount: _access.branches.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) => _tile(_access.branches[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(WorkBranch branch) {
    final isActive = branch.id == _access.activeId;
    final until = branch.validUntil;
    final tags = [
      if (branch.isHome) 'Lokasi utama',
      if (!branch.canAttend) 'Hanya melihat',
      if (until != null) 'Sampai ${_date(until)}',
    ];
    return Semantics(
      button: true,
      selected: isActive,
      child: Material(
        color: isActive ? const Color(0xFFF0F7FF) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: isActive ? const Color(0xFF2563EB) : AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _switchingId == null ? () => _select(branch) : null,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(
                  branch.canAttend ? Icons.location_on_rounded : Icons.visibility_outlined,
                  size: 20,
                  color: isActive ? const Color(0xFF2563EB) : AppColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        branch.nama,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                      ),
                      if ((branch.alamat ?? '').trim().isNotEmpty)
                        Text(
                          branch.alamat!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        ),
                      if (tags.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            tags.join(' · '),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.accent),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (_switchingId == branch.id)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                  )
                else if (isActive)
                  const Icon(Icons.check_circle_rounded, size: 20, color: Color(0xFF2563EB)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _date(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

class _Note extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _Note({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12, color: color, height: 1.3))),
        ],
      ),
    );
  }
}
