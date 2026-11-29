import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/devices/qr_scanner_dialog.dart';

void main() {
  testWidgets('QrScannerDialog renders camera viewfinder, PIN field, and allows connecting', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? joinedPin;
    String? joinedRole;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () {
                QrScannerDialog.show(
                  ctx,
                  onSessionJoined: (pin, role) {
                    joinedPin = pin;
                    joinedRole = role;
                  },
                );
              },
              child: const Text('Open Scanner'),
            ),
          ),
        ),
      ),
    );

    // Open dialog
    await tester.tap(find.text('Open Scanner'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Verify elements
    expect(find.text('TrueLap QR Scanner'), findsOneWidget);
    expect(find.byKey(const Key('input_session_pin')), findsOneWidget);
    expect(find.byKey(const Key('btn_simulate_qr_scan')), findsOneWidget);

    // Tap simulate scan
    await tester.tap(find.byKey(const Key('btn_simulate_qr_scan')));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify PIN is populated
    expect(find.text('482910'), findsWidgets);

    // Submit join
    await tester.tap(find.byKey(const Key('btn_confirm_join_session')));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(joinedPin, equals('482910'));
    expect(joinedRole, equals('STARTER_DEVICE'));
  });
}
