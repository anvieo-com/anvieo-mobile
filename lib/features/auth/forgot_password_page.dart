import 'package:material_ui/material_ui.dart';

class ForgotPasswordPage extends StatelessWidget {
  const ForgotPasswordPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lupa Password'),
      ),
      body: const Center(
        child: Text('Halaman lupa password akan ditampilkan di sini.'),
      ),
    );
  }
}
