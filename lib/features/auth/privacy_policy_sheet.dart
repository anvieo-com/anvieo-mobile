import 'package:material_ui/material_ui.dart';

class PrivacyPolicySheet {
  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const PrivacyPolicySheetContent(),
    );
  }
}

class PrivacyPolicySheetContent extends StatelessWidget {
  const PrivacyPolicySheetContent({super.key});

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
            Text('Kebijakan Privasi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            SizedBox(height: 16),
            Text('Isi kebijakan privasi penggunaan aplikasi Anvieo ESS akan ditampilkan di sini.'),
          ],
        ),
      ),
    );
  }
}
