import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/app/truelap_app.dart';

void main() {
  testWidgets('Clean state app launch presents Join or Create Tournament and does not seed dummy Athletics Championship 2026', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Launch app in onboarding mode without pre-configured initialEvent
    await tester.pumpWidget(const MaterialApp(
      home: TrueLapHomeScreen(requireTournamentOnboarding: true),
    ));
    await tester.pumpAndSettle();

    // Verify user lands in the Join or Create Tournament lobby
    expect(find.byKey(const Key('screen_tournament_onboarding_lobby')), findsOneWidget);
    expect(find.text('Join or Create Tournament'), findsWidgets);
    expect(find.byKey(const Key('btn_onboarding_scan_join')), findsOneWidget);
    expect(find.byKey(const Key('btn_onboarding_create_tournament')), findsOneWidget);

    // Verify hardcoded Athletics Championship 2026 is NOT present
    expect(find.text('Athletics Championship 2026'), findsNothing);
  });
}
