import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/app/truelap_app.dart';

void main() {
  setUp(() async {
    final stateFile = File('${Directory.systemTemp.path}/truelap_tournament_state_v1.json');
    if (await stateFile.exists()) {
      await stateFile.delete();
    }
    final orgFile = File('${Directory.systemTemp.path}/truelap_org_state_v1.json');
    if (await orgFile.exists()) {
      await orgFile.delete();
    }
    final ctxFile = File('${Directory.systemTemp.path}/truelap_active_context_v1.json');
    if (await ctxFile.exists()) {
      await ctxFile.delete();
    }
  });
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

  testWidgets('Production ready: clean workspace launch has NO default org, races, participants, or race categories', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(
      home: TrueLapHomeScreen(requireTournamentOnboarding: false),
    ));
    await tester.pumpAndSettle();

    // Verify clean workspace with NO dummy org, races, participants, or categories
    expect(find.text('org_primary'), findsNothing);
    expect(find.text('Mahato Athletics Sports Federation'), findsNothing);
    expect(find.text('Athletics Championship 2026'), findsNothing);
    expect(find.text('Boys U16'), findsNothing);
    expect(find.text('Girls U16'), findsNothing);
    expect(find.text('Senior Men'), findsNothing);
    expect(find.text('Aarav Sharma'), findsNothing);
    expect(find.text('Arjun Sharma'), findsNothing);

    // Verify context header accurately indicates clean idle state and Race Control is gated
    expect(find.text('No Active Tournament'), findsWidgets);
    expect(find.byKey(const Key('race_control_inactive_gate')), findsOneWidget);
    expect(find.byKey(const Key('home_btn_starter')), findsNothing);
    expect(find.byKey(const Key('home_btn_photo_finish')), findsNothing);

    // Open drawer if needed and tap Switch Tournament to verify empty state
    final switchBtnFinder = find.byKey(const Key('btn_drawer_switch_tournament'));
    if (switchBtnFinder.evaluate().isEmpty) {
      final scaffoldState = tester.firstState<ScaffoldState>(find.byType(Scaffold).first);
      scaffoldState.openDrawer();
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(switchBtnFinder);
    await tester.tap(switchBtnFinder);
    await tester.pumpAndSettle();

    expect(find.text('No tournaments yet'), findsOneWidget);
    expect(find.text('Create a new tournament or scan a QR code to join.'), findsOneWidget);

    // Close Switch Tournament dialog
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Open Organizations from drawer and create an organization
    final orgNavFinder = find.byKey(const Key('drawer_item_organizations'));
    await tester.ensureVisible(orgNavFinder);
    await tester.tap(orgNavFinder);
    await tester.pumpAndSettle();

    expect(find.text('No organizations yet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_create_organization')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('field_org_name')), 'City Track Club');
    await tester.tap(find.byKey(const Key('btn_save_organization')));
    await tester.pumpAndSettle();

    expect(find.text('City Track Club'), findsWidgets);

    // Open Organization ID & QR dialog
    final qrBtn = find.byIcon(Icons.qr_code_2).first;
    await tester.tap(qrBtn);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('org_qr_image')), findsOneWidget);
    expect(find.byKey(const Key('btn_copy_org_id')), findsOneWidget);
    expect(find.byKey(const Key('btn_copy_org_qr_link')), findsOneWidget);
    expect(find.textContaining('Org ID: org_'), findsOneWidget);
  });

  testWidgets('On Login user must join/create an Organization which persists as default org, and Copy option is removed from Tournaments', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. Launch app unauthenticated without initialEvent
    await tester.pumpWidget(const TrueLapApp());
    await tester.pumpAndSettle();

    // Sign in as Guest
    await tester.tap(find.byKey(const Key('btn_guest_entry')));
    await tester.pumpAndSettle();

    // Verify Organization Onboarding gate is shown with Search & QR options
    expect(find.byKey(const Key('screen_organization_onboarding')), findsOneWidget);
    expect(find.text('Join or Create Organization'), findsOneWidget);
    expect(find.byKey(const Key('field_search_organizations')), findsOneWidget);
    expect(find.byKey(const Key('btn_onboarding_scan_org_qr')), findsOneWidget);

    // Create Organization -> becomes default org and enters workspace
    await tester.tap(find.byKey(const Key('btn_onboarding_create_org')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('field_org_name')), 'Metro Track Club');
    await tester.tap(find.byKey(const Key('btn_save_organization')));
    await tester.pumpAndSettle();

    // Verify workspace entered and Copy option is absent in Tournaments tab
    expect(find.byKey(const Key('screen_organization_onboarding')), findsNothing);
    await tester.tap(find.byKey(const Key('drawer_item_tournaments')));
    await tester.pumpAndSettle();
    expect(find.text('Organization: Metro Track Club'), findsOneWidget);
    expect(find.byIcon(Icons.copy), findsNothing);
    expect(find.text('Duplicate as Template'), findsNothing);

    // 2. Re-launch app and log in again -> Metro Track Club is remembered as default org
    await tester.pumpWidget(TrueLapApp(key: UniqueKey()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_guest_entry')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('screen_organization_onboarding')), findsNothing);
    await tester.tap(find.byKey(const Key('drawer_item_tournaments')));
    await tester.pumpAndSettle();
    expect(find.text('Organization: Metro Track Club'), findsOneWidget);
  });
}
