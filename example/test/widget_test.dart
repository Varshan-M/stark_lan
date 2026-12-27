import 'package:flutter_test/flutter_test.dart';
import 'package:stark_lan_example/main.dart';

void main() {
  testWidgets('renders StarkLAN Demo home page', (WidgetTester tester) async {
    await tester.pumpWidget(const StarkLanExampleApp());
    expect(find.text('StarkLAN Demo'), findsOneWidget);
    expect(find.text('Pair Device'), findsOneWidget);
  });
}
