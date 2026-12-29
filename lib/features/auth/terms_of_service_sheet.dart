import 'package:material_ui/material_ui.dart';

class TermsOfServiceSheet {
  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const TermsOfServiceSheetContent(),
    );
  }
}

class TermsOfServiceSheetContent extends StatelessWidget {
  const TermsOfServiceSheetContent({super.key});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        padding: const EdgeInsets.all(20),
        child: ListView(
          controller: scrollController,
          children: const [
            Text('Syarat & Ketentuan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            SizedBox(height: 16),
            Text('Isi syarat dan ketentuan penggunaan aplikasi Anvieo ESS akan ditampilkan di sini.'),
          ],
        ),
      ),
    );
  }
}
