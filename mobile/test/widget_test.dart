import 'package:flutter_test/flutter_test.dart';
import 'package:jarfi_mobile/main.dart';

void main() {
  testWidgets('JarfiApp renders Gojek-style login screen by default', (WidgetTester tester) async {
    await tester.pumpWidget(const JarfiApp(initialDarkMode: false));
    expect(find.text('JARFI NOC'), findsOneWidget);
  });
}
