import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prueba1/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // El canal nativo `yachay/device` no existe en tests: se simula la RAM
    // de un celular de gama media-alta para que el flujo arranque normal.
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('yachay/device');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'availableRamMB' => 4096,
        'totalRamMB' => 8192,
        'hasOpenCL' => false,
        _ => null,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    // MyApp builds the DownloadScreen; the model plugin is not initialized
    // in tests, so we only verify the app widget builds without a failure.
    await tester.pumpWidget(const MyApp());
    expect(find.byType(MyApp), findsOneWidget);
  });
}
