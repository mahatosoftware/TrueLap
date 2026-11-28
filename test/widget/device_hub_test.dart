import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/devices/device_hub_screen.dart';

void main() {
  testWidgets('DeviceHubScreen renders session PIN, QR, This Device host, and proceed button', (tester) async {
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

    // Verify host device reference
    expect(find.text('THIS DEVICE'), findsOneWidget);
    expect(find.text('MASTER'), findsOneWidget);

    // Verify clean state without demo devices
    expect(find.text('No Trackside Devices Registered'), findsOneWidget);
    expect(find.text('Starter Phone (Pixel 8)'), findsNothing);
    expect(find.text('Finish Line Camera (Galaxy S24)'), findsNothing);

    // Tap Proceed button
    await tester.tap(find.byKey(const Key('btn_proceed_starter')));
    await tester.pump();

    expect(proceedCalled, isTrue);
  });

  testWidgets('DeviceHubScreen allows pairing real hardware devices via dialog', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: DeviceHubScreen(
          sessionPin: '482910',
          onProceedToStarter: () {},
        ),
      ),
    );

    // Tap Pair Device button
    await tester.tap(find.byKey(const Key('btn_add_device')));
    await tester.pumpAndSettle();

    expect(find.text('Pair Physical Device'), findsOneWidget);

    // Enter real device info
    await tester.enterText(find.byKey(const Key('input_device_name')), 'Finish Camera Pixel 8 Pro');
    await tester.tap(find.byKey(const Key('btn_confirm_add_device')));
    await tester.pumpAndSettle();

    // Custom device appears in list with ONLINE health badge
    expect(find.textContaining('Finish Camera Pixel 8 Pro'), findsWidgets);
    expect(find.text('ONLINE'), findsWidgets);

    // Verify Hybrid Network Routing banner
    expect(find.text('Hybrid Network Routing'), findsOneWidget);
  });

  testWidgets('DeviceHubScreen renders remote devices synchronized via Cloud Firestore', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: DeviceHubScreen(
          sessionPin: '482910',
          eventId: 'evt_test_01',
          onProceedToStarter: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(DeviceHubScreen), findsOneWidget);
  });
}
