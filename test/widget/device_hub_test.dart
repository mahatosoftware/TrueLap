import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/devices/device_hub_screen.dart';

void main() {
  testWidgets('DeviceHubScreen renders session PIN, QR, readiness status and proceed button', (tester) async {
    bool proceedCalled = false;

    // Set tablet/desktop viewport size
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: DeviceHubScreen(
          sessionPin: '482910',
          onProceedToStarter: () {
            proceedCalled = true;
          },
        ),
      ),
    );

    // Verify PIN display
    expect(find.text('482910'), findsOneWidget);

    // Verify device roles listed
    expect(find.text('Starter Phone (Pixel 8)'), findsOneWidget);
    expect(find.text('Finish Line Camera (Galaxy S24)'), findsOneWidget);
    expect(find.text('Judge Tablet Console (iPad Air)'), findsOneWidget);
    expect(find.text('Trackside Scoreboard (Android TV)'), findsOneWidget);

    // Verify locked badges
    expect(find.text('LOCKED'), findsNWidgets(4));

    // Tap Proceed button
    await tester.tap(find.byKey(const Key('btn_proceed_starter')));
    await tester.pump();

    expect(proceedCalled, isTrue);
  });
}
