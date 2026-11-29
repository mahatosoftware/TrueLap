import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/app/truelap_app.dart';
import 'package:truelap/core/models/domain_models.dart';

void main() {
  final testEvent = Event(
    id: 'evt_competition_2026',
    orgId: 'org_primary',
    name: 'Athletics Championship 2026',
    venue: 'Main Synthetic Track & Field',
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 1, 3),
    sessionPin: '482910',
  );

  const testRace = Race(
    id: 'race_100m',
    eventId: 'evt_competition_2026',
    sportType: 'ATHLETICS',
    category: 'Open Category',
    discipline: '100m Sprint',
    distanceMeters: 100,
    state: RaceLifecycleState.ready,
  );

  testWidgets('TrueLap app launches into TrueLap Dashboard and navigates modules', (tester) async {
    // Landscape tablet viewport
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(TrueLapApp(
      initialUserAuthenticated: true,
      initialEvent: testEvent,
      initialRace: testRace,
    ));

    // Verify App Bar Branding & Event title
    expect(find.text('TrueLap'), findsOneWidget);
    expect(find.text('PRO'), findsWidgets);
    expect(find.textContaining('Athletics Championship 2026'), findsWidgets);
    expect(find.textContaining('Sync: ±0.8ms'), findsOneWidget);

    // Verify Race Control Race Card & Primary Actions
    expect(find.text('Open Category — 100m Sprint'), findsWidgets);
    expect(find.byKey(const Key('card_device_hub')), findsOneWidget);
    expect(find.byKey(const Key('home_btn_starter')), findsOneWidget);
    expect(find.byKey(const Key('home_btn_photo_finish')), findsOneWidget);

    // Verify Results tab has Scoreboard TV (via NavigationDrawer on desktop)
    final drawerScroll = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('drawer_item_results')),
      150,
      scrollable: drawerScroll,
    );
    await Scrollable.ensureVisible(
      tester.element(find.byKey(const Key('drawer_item_results'))),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawer_item_results')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('card_scoreboard_tv')), findsOneWidget);

    // Return to Race Control tab via Drawer
    await tester.tap(find.byKey(const Key('drawer_item_race_control')));
    await tester.pumpAndSettle();

    // Verify Desktop collapsible drawer toggle works
    await tester.tap(find.byKey(const Key('btn_open_drawer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer_item_tournaments')), findsNothing);
    await tester.tap(find.byKey(const Key('btn_open_drawer')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer_item_tournaments')), findsOneWidget);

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

    expect(find.text('WAITING FOR CAMERA'), findsOneWidget);
    expect(find.byKey(const Key('btn_marks')), findsOneWidget);
  });

  testWidgets('TrueLap Dashboard renders cleanly on mobile screen without text overflow', (tester) async {
    // Standard compact mobile viewport
    tester.view.physicalSize = const Size(360, 690);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(TrueLapApp(
      initialUserAuthenticated: true,
      initialEvent: testEvent,
      initialRace: testRace,
    ));
    await tester.pumpAndSettle();

    expect(find.text('TrueLap'), findsOneWidget);
    expect(find.byKey(const Key('home_btn_starter')), findsOneWidget);

    // Verify Mobile Modal Drawer opens via hamburger icon
    await tester.tap(find.byKey(const Key('btn_open_drawer')));
    await tester.pumpAndSettle();
    expect(find.text('Active Tournament'), findsOneWidget);
    expect(find.byKey(const Key('drawer_item_race_control')), findsOneWidget);

    // Switch to Light Theme via App Settings & Theme and verify no overflow & dark text on light surface
    final drawerScroll = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('drawer_item_app_settings')),
      200,
      scrollable: drawerScroll,
    );
    await tester.tap(find.byKey(const Key('drawer_item_app_settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light Theme'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final ctx = tester.element(find.text('Open Category — 100m Sprint').first);
    expect(Theme.of(ctx).brightness, Brightness.light);
    expect(Theme.of(ctx).colorScheme.onSurface, isNot(Colors.white));
  });
}
