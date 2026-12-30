import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Isian yang nilainya dipilih, bukan diketik (jenis, tanggal, jam). Tanpa
/// [onTap] isinya terkunci. [validator] membaca nilai asli di halaman, karena
/// [text] hanya tulisan yang ditampilkan.
class PickerField extends StatelessWidget {
  final String label;
  final String hint;
  final IconData icon;
  final String text;
  final VoidCallback? onTap;
  final String? Function() validator;

  const PickerField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.text,
    required this.onTap,
    required this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return FormField<void>(
      validator: (_) => validator(),
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textPrimary)),
          const SizedBox(height: 6),
          Semantics(
            button: onTap != null,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onTap,
              child: InputDecorator(
                isEmpty: text.isEmpty,
                decoration: InputDecoration(
                  hintText: hint,
                  // Pesan hilang begitu nilainya diisi, tanpa menunggu kirim ulang.
                  errorText: field.hasError ? validator() : null,
                  prefixIcon: Icon(icon, color: AppColors.textSecondary, size: 18),
                  suffixIcon: onTap == null
                      ? null
                      : const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textSecondary, size: 20),
                ),
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
