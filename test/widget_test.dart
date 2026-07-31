import 'package:flutter_test/flutter_test.dart';

import 'package:prueba1/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // MyApp builds the DownloadScreen; the plugin is not initialized in tests,
    // so we only verify the app widget builds without a loading failure.
    await tester.pumpWidget(const MyApp());
    expect(find.byType(MyApp), findsOneWidget);
  });
}
