import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

const _steps = [
  'Hubungi HR atau admin perusahaan Anda, lalu minta password akun Anda direset.',
  'Masuk dengan No. HP atau email Anda dan password sementara dari HR.',
  'Buat password baru saat diminta. Setelah itu aplikasi bisa dipakai lagi.',
];

/// Password hanya bisa direset HR dari portal; halaman ini menjelaskan caranya.
class ForgotPasswordPage extends StatelessWidget {
  const ForgotPasswordPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Lupa Password')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'Password direset oleh HR',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 20),
            for (final (index, step) in _steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        step,
                        style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Kembali ke halaman masuk'),
            ),
          ],
        ),
      ),
    );
  }
}
