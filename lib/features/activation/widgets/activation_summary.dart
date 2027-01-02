import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Ringkasan data aktivasi yang diperiksa karyawan sebelum akunnya dibuat.
class ActivationSummary extends StatelessWidget {
  const ActivationSummary({
    super.key,
    required this.name,
    required this.nik,
    required this.phone,
    required this.email,
    this.photo,
    this.onEdit,
  });

  final String name;
  final String nik;
  final String phone;
  final String email;
  final Uint8List? photo;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildIdentity(context),
        const SizedBox(height: 14),
        _SummaryCard(
          title: 'Data karyawan',
          trailing: TextButton(
            onPressed: onEdit,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              padding: EdgeInsets.zero,
              alignment: Alignment.centerRight,
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Ubah'),
          ),
          rows: [
            _SummaryRow(
              icon: Icons.badge_outlined,
              label: 'NIK karyawan',
              value: nik,
            ),
            _SummaryRow(
              icon: Icons.phone_outlined,
              label: 'Nomor HP',
              value: phone,
            ),
            _SummaryRow(
              icon: Icons.mail_outline_rounded,
              label: 'Email',
              value: email.isEmpty ? 'Tidak diisi' : email,
              muted: email.isEmpty,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const _SummaryCard(
          title: 'Keamanan akun',
          rows: [
            _SummaryRow(
              icon: Icons.face_outlined,
              label: 'Verifikasi wajah',
              value: 'Tersimpan',
              done: true,
            ),
            _SummaryRow(
              icon: Icons.lock_outline_rounded,
              label: 'Kata sandi',
              value: 'Sudah dibuat',
              done: true,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.accent,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Login berikutnya memakai NIK dan kata sandi ini, di HP yang sama.',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildIdentity(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primaryDark, AppColors.primaryLight],
        ),
      ),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 92,
                height: 92,
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: ClipOval(
                  child: photo == null
                      ? _photoPlaceholder()
                      : Image.memory(
                          photo!,
                          fit: BoxFit.cover,
                          cacheWidth: 360,
                          semanticLabel: 'Foto wajah Anda',
                          errorBuilder: (_, _, _) => _photoPlaceholder(),
                        ),
                ),
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            name.isEmpty ? nik : name,
            textAlign: TextAlign.center,
            style: textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Data Anda sudah lengkap. Periksa sekali lagi sebelum akun diaktifkan.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoPlaceholder() {
    return const ColoredBox(
      color: Color(0xFFE8EFFA),
      child: Icon(Icons.person_rounded, size: 48, color: AppColors.accent),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.title, required this.rows, this.trailing});

  final String title;
  final Widget? trailing;
  final List<_SummaryRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
          for (final row in rows) ...[
            const Divider(height: 1, color: AppColors.border),
            row,
          ],
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
    this.muted = false,
    this.done = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool muted;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.accent),
            const SizedBox(width: 12),
            Text(label, style: textTheme.bodyMedium?.copyWith(fontSize: 13)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: textTheme.bodyLarge?.copyWith(
                  fontSize: 14,
                  fontWeight: muted ? FontWeight.w400 : FontWeight.w600,
                  color: done
                      ? AppColors.success
                      : muted
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
              ),
            ),
            if (done) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: AppColors.success,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
