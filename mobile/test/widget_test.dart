import 'package:flutter_test/flutter_test.dart';
import 'package:jarfi_mobile/main.dart';

void main() {
  testWidgets('JarfiApp renders login screen by default', (WidgetTester tester) async {
    await tester.pumpWidget(const JarfiApp(initialDarkMode: true));
    expect(find.text('JARFI NOC MOBILE'), findsOneWidget);
  });
}
