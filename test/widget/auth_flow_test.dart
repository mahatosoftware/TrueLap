import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/app/truelap_app.dart';

void main() {
  testWidgets('TrueLap unauthenticated user is gated to LoginScreen and can authenticate', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. Launch app unauthenticated
    await tester.pumpWidget(const TrueLapApp());

    // Verify LoginScreen is displayed
    expect(find.text('TrueLap'), findsOneWidget);
    expect(find.text('Every Race. Every Result. Fair.'), findsOneWidget);
    expect(find.byKey(const Key('input_email')), findsOneWidget);
    expect(find.byKey(const Key('input_password')), findsOneWidget);
    expect(find.byKey(const Key('btn_sign_in_submit')), findsOneWidget);
    expect(find.byKey(const Key('btn_google_sign_in')), findsOneWidget);
    expect(find.byKey(const Key('btn_guest_entry')), findsOneWidget);

    // 2. Validate empty input error
    await tester.tap(find.byKey(const Key('btn_sign_in_submit')));
    await tester.pump();
    expect(find.text('Please enter both email and password.'), findsOneWidget);

    // 3. Toggle to Register tab
    await tester.tap(find.byKey(const Key('tab_register')));
    await tester.pump();
    expect(find.byKey(const Key('input_register_name')), findsOneWidget);
    expect(find.byKey(const Key('dropdown_register_role')), findsOneWidget);
    expect(find.text('Create Official Account'), findsOneWidget);

    // 4. Authenticate as Guest / Scoreboard Mode
    await tester.tap(find.byKey(const Key('btn_guest_entry')));
    await tester.pumpAndSettle();

    // Verify user is transitioned to TrueLapHomeScreen
    expect(find.textContaining('Athletics Championship 2026'), findsWidgets);
    expect(find.byKey(const Key('btn_open_drawer')), findsOneWidget);

    // 5. Test Logout Flow via App Drawer
    await tester.tap(find.byKey(const Key('btn_open_drawer')));
    await tester.pumpAndSettle();
    final drawerScrollable = find.descendant(
      of: find.byType(Drawer),
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('btn_logout')),
      200,
      scrollable: drawerScrollable,
    );
    await tester.tap(find.byKey(const Key('btn_logout')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_confirm_logout')), findsOneWidget);
    expect(find.text('Are you sure you want to sign out of TrueLap? You will be returned to the login screen.'), findsOneWidget);

    // Confirm Logout
    await tester.tap(find.byKey(const Key('btn_confirm_logout')));
    await tester.pumpAndSettle();

    // Verify user is taken back to LoginScreen
    expect(find.byKey(const Key('input_email')), findsOneWidget);
    expect(find.byKey(const Key('btn_sign_in_submit')), findsOneWidget);
  });
}
