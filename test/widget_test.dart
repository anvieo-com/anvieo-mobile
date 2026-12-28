import 'package:flutter_test/flutter_test.dart';
import 'package:anvieo_mobile/main.dart';

void main() {
  testWidgets('App should render login page', (WidgetTester tester) async {
    await tester.pumpWidget(const AnvieoApp());
    expect(find.text('Selamat Datang'), findsOneWidget);
  });
}
