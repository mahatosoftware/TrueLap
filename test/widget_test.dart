import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/app/truelap_app.dart';

void main() {
  testWidgets('TrueLap app launches into TrueLap Dashboard and navigates modules', (tester) async {
    // Landscape tablet viewport
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TrueLapApp(initialUserAuthenticated: true));

    // Verify App Bar Branding & Event title
    expect(find.text('TrueLap'), findsOneWidget);
    expect(find.text('PRO'), findsOneWidget);
    expect(find.textContaining('St. Jude Annual Athletics Championship 2026'), findsOneWidget);
    expect(find.textContaining('Sync: ±0.8ms'), findsOneWidget);

    // Verify Dashboard Race Card
    expect(find.text('Boys U-16 — 100m Final'), findsOneWidget);

    // Verify Module Cards
    expect(find.byKey(const Key('card_device_hub')), findsOneWidget);
    expect(find.byKey(const Key('card_starter_screen')), findsOneWidget);
    expect(find.byKey(const Key('card_photo_finish_screen')), findsOneWidget);
    expect(find.byKey(const Key('card_scoreboard_tv')), findsOneWidget);

    // Open Device Hub
    await tester.tap(find.byKey(const Key('card_device_hub')));
    await tester.pumpAndSettle();

    expect(find.text('TrueLap Device Hub'), findsOneWidget);
    expect(find.text('482910'), findsOneWidget);

    // Go back to Home
    Navigator.of(tester.element(find.text('TrueLap Device Hub'))).pop();
    await tester.pumpAndSettle();

    // Open Starter Console
    await tester.tap(find.byKey(const Key('home_btn_starter')));
    await tester.pumpAndSettle();

    expect(find.text('ALL SYSTEMS READY'), findsOneWidget);
    expect(find.byKey(const Key('btn_marks')), findsOneWidget);
  });

  testWidgets('TrueLap Dashboard renders cleanly on mobile screen without text overflow', (tester) async {
    // Standard compact mobile viewport
    tester.view.physicalSize = const Size(360, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const TrueLapApp(initialUserAuthenticated: true));
    await tester.pumpAndSettle();

    expect(find.text('TrueLap'), findsOneWidget);
    expect(find.byKey(const Key('home_btn_starter')), findsOneWidget);
  });
}
