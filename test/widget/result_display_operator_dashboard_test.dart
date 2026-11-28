import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/result_display_queue_service.dart';
import 'package:truelap/features/scoreboard/result_display_operator_dashboard.dart';

void main() {
  group('ResultDisplayOperatorDashboard Widget Tests', () {
    late ResultDisplayQueueService queueService;
    late Event mockEvent;

    setUp(() {
      queueService = ResultDisplayQueueService();
      mockEvent = Event(
        id: 'evt_sports_day_2026',
        name: 'Annual Athletics Championship 2026',
        orgId: 'org_apex',
        startDate: DateTime.now(),
        endDate: DateTime.now(),
        venue: 'National Stadium Track A',
      );
    });

    Widget createTestableWidget() {
      return MaterialApp(
        home: ResultDisplayOperatorDashboard(
          event: mockEvent,
          currentOperatorId: 'op_vikram',
          currentOperatorName: 'Vikram Operator',
          queueService: queueService,
          availableDisplays: const [
            {'id': 'disp_main_led', 'name': 'Main Stadium LED'},
            {'id': 'disp_vip_lounge', 'name': 'VIP Lounge TV'},
          ],
        ),
      );
    }

    testWidgets('Renders dashboard header, tabs, and filter elements', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(createTestableWidget());
      await tester.pumpAndSettle();

      expect(find.text('Annual Athletics Championship 2026 — Result Display Queue'), findsOneWidget);
      expect(find.textContaining('Operator: Vikram Operator'), findsOneWidget);
      expect(find.textContaining('Connected Displays: 2'), findsOneWidget);

      // Verify the 5 Tabs
      expect(find.text('Pending (0)'), findsOneWidget);
      expect(find.text('Ready / Claimed (0)'), findsOneWidget);
      expect(find.text('Displaying (0)'), findsOneWidget);
      expect(find.text('Completed (0)'), findsOneWidget);
      expect(find.text('On Hold / Failed (0)'), findsOneWidget);

      // Verify Metric Header cards
      expect(find.text('PENDING'), findsOneWidget);
      expect(find.text('ON AIR'), findsOneWidget);
      expect(find.text('COMPLETED'), findsOneWidget);
      expect(find.text('ON HOLD'), findsOneWidget);
    });

    testWidgets('Displays enqueued pending item and allows operator to claim it', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final officialResult = OfficialResult(
        id: 'res_100m_h1',
        raceId: 'race_100m',
        heatId: 'heat_1',
        version: 1,
        refereeUserId: 'ref_patel',
        refereeSignature: 'ref_signature_data',
        signedAt: DateTime.now(),
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 3,
            bibNumber: '101',
            participantName: 'Arjun Das',
            teamName: 'Red House',
            elapsedMillis: 10450,
            formattedTime: '00:10.45',
          ),
          RankedAthlete(
            rank: 2,
            laneNumber: 4,
            bibNumber: '102',
            participantName: 'Rohan Roy',
            teamName: 'Blue House',
            elapsedMillis: 10580,
            formattedTime: '00:10.58',
          ),
        ],
      );

      await queueService.enqueueApprovedResult(
        organizationId: 'org_apex',
        eventId: 'evt_sports_day_2026',
        categoryId: 'cat_u16',
        categoryName: 'Boys U16',
        raceId: 'race_100m',
        raceName: '100m Sprint',
        heatId: 'heat_1',
        heatNumber: 1,
        officialResult: officialResult,
      );

      await tester.pumpWidget(createTestableWidget());
      await tester.pumpAndSettle();

      // Check tab updated to 1
      expect(find.text('Pending (1)'), findsOneWidget);
      expect(find.text('Boys U16 • 100m Sprint (Heat 1)'), findsOneWidget);
      expect(find.text('1st Place: #101 Arjun Das'), findsOneWidget);
      expect(find.text('Status: Unclaimed'), findsOneWidget);

      // Find "Claim Result" button
      final claimButton = find.widgetWithText(ElevatedButton, 'Claim Result');
      expect(claimButton, findsOneWidget);

      // Tap Claim
      await tester.tap(claimButton);
      await tester.pumpAndSettle();

      // Now Pending should be 0 and Ready / Claimed should be 1
      expect(find.text('Pending (0)'), findsOneWidget);
      expect(find.text('Ready / Claimed (1)'), findsOneWidget);
    });

    testWidgets('Opens Review & Prepare dialog to select template and targets', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final officialResult = OfficialResult(
        id: 'res_200m_h1',
        raceId: 'race_200m',
        heatId: 'heat_1',
        version: 1,
        refereeUserId: 'ref_patel',
        refereeSignature: 'signature',
        signedAt: DateTime.now(),
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 2,
            bibNumber: '201',
            participantName: 'Kiran Rao',
            teamName: 'Green House',
            elapsedMillis: 21450,
            formattedTime: '00:21.45',
          ),
        ],
      );

      final item = await queueService.enqueueApprovedResult(
        organizationId: 'org_apex',
        eventId: 'evt_sports_day_2026',
        categoryId: 'cat_open',
        categoryName: 'Open Men',
        raceId: 'race_200m',
        raceName: '200m Final',
        heatId: 'heat_1',
        heatNumber: 1,
        officialResult: officialResult,
      );

      await queueService.claimQueueItem(
        queueItemId: item.queueItemId,
        operatorUserId: 'op_vikram',
        operatorName: 'Vikram Operator',
      );

      await tester.pumpWidget(createTestableWidget());
      await tester.pumpAndSettle();

      // Switch to Ready / Claimed tab
      await tester.tap(find.text('Ready / Claimed (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Open Men • 200m Final (Heat 1)'), findsOneWidget);
      expect(find.text('Claimed by: Vikram Operator'), findsOneWidget);

      // Tap Prepare / Change Template
      final prepareButton = find.widgetWithText(OutlinedButton, 'Prepare / Change Template');
      expect(prepareButton, findsOneWidget);
      await tester.tap(prepareButton);
      await tester.pumpAndSettle();

      // Verify Modal Dialog Opened
      expect(find.text('Prepare Result — Open Men 200m Final'), findsOneWidget);
      expect(find.text('1. SELECT PRESENTATION TEMPLATE:'), findsOneWidget);
      expect(find.text('2. TARGET DISPLAY SCREENS:'), findsOneWidget);
      expect(find.text('Main Stadium LED'), findsOneWidget);
      expect(find.text('VIP Lounge TV'), findsOneWidget);

      // Save & Set to Ready
      final saveButton = find.widgetWithText(ElevatedButton, 'Save & Set to Ready');
      expect(saveButton, findsOneWidget);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // Dialog closed
      expect(find.text('Prepare Result — Open Men 200m Final'), findsNothing);
    });

    testWidgets('Broadcasts result to Displaying and Marks Completed with exception check', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final officialResult = OfficialResult(
        id: 'res_400m_h1',
        raceId: 'race_400m',
        heatId: 'heat_1',
        version: 1,
        refereeUserId: 'ref_patel',
        refereeSignature: 'signature',
        signedAt: DateTime.now(),
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 4,
            bibNumber: '401',
            participantName: 'Dev Sharma',
            teamName: 'Yellow House',
            elapsedMillis: 48900,
            formattedTime: '00:48.90',
          ),
        ],
      );

      final item = await queueService.enqueueApprovedResult(
        organizationId: 'org_apex',
        eventId: 'evt_sports_day_2026',
        categoryId: 'cat_open',
        categoryName: 'Open Men',
        raceId: 'race_400m',
        raceName: '400m Hurdles',
        heatId: 'heat_1',
        heatNumber: 1,
        officialResult: officialResult,
      );

      await queueService.claimQueueItem(
        queueItemId: item.queueItemId,
        operatorUserId: 'op_vikram',
        operatorName: 'Vikram Operator',
      );

      await tester.pumpWidget(createTestableWidget());
      await tester.pumpAndSettle();

      // Switch to Ready / Claimed tab
      await tester.tap(find.text('Ready / Claimed (1)'));
      await tester.pumpAndSettle();

      // Broadcast Result
      final broadcastButton = find.widgetWithText(ElevatedButton, 'Broadcast Result (Display)');
      expect(broadcastButton, findsOneWidget);
      await tester.tap(broadcastButton);
      await tester.pumpAndSettle();

      // Check Displaying Tab
      expect(find.text('Displaying (1)'), findsOneWidget);
      await tester.tap(find.text('Displaying (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Mark as Completed'), findsOneWidget);

      // Tap Mark as Completed
      await tester.tap(find.widgetWithText(ElevatedButton, 'Mark as Completed'));
      await tester.pumpAndSettle();

      // Verify Confirm Dialog
      expect(find.text('Confirm Display Task Completion'), findsOneWidget);
      expect(find.text('TARGET SCREEN RENDERING STATUS:'), findsOneWidget);

      // Confirm in dialog
      final confirmButton = find.widgetWithText(ElevatedButton, 'Confirm & Complete');
      expect(confirmButton, findsOneWidget);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      // Completed tab now has 1 item
      expect(find.text('Completed (1)'), findsOneWidget);
      await tester.tap(find.text('Completed (1)'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Completed by op_vikram'), findsOneWidget);
    });
  });
}
