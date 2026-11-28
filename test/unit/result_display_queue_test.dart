import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/display_queue_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/result_display_queue_service.dart';

void main() {
  group('TrueLap Centralized Result Display Queue - Mandatory Scenarios', () {
    late ResultDisplayQueueService queueService;

    const testOrgId = 'org_athletics_fed';
    const testEventId = 'evt_championship_2026';

    setUp(() {
      queueService = ResultDisplayQueueService();
    });

    // ------------------------------------------------------------------------
    // SCENARIO A: NORMAL RACE (END-TO-END PUBLICATION LIFECYCLE)
    // ------------------------------------------------------------------------
    test('Scenario A — Normal Race: Approval -> Enqueue -> Unchanged Display -> Claim -> Broadcast -> Ack -> Explicit Completion -> History', () async {
      // 1. Race finishes and judge approves official result
      final officialResult = OfficialResult(
        id: 'res_100m_u16_h1',
        raceId: 'race_100m_u16',
        heatId: 'heat_1',
        version: 1,
        refereeUserId: 'usr_referee_01',
        refereeSignature: 'SIG_REF_100M_H1',
        signedAt: DateTime.now(),
        rankings: const [
          RankedAthlete(rank: 1, laneNumber: 4, bibNumber: '101', participantName: 'Arjun Sharma', teamName: 'Red House', elapsedMillis: 11450, formattedTime: '11.45s', points: 10),
          RankedAthlete(rank: 2, laneNumber: 5, bibNumber: '102', participantName: 'Rahul Verma', teamName: 'Blue House', elapsedMillis: 11800, formattedTime: '11.80s', points: 7),
        ],
      );

      // 2. Result is approved and backend creates queue item
      final queueItem = await queueService.enqueueApprovedResult(
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_boys_u16',
        categoryName: 'Boys U16',
        raceId: 'race_100m_u16',
        raceName: '100m Sprint',
        heatId: 'heat_1',
        heatNumber: 1,
        officialResult: officialResult,
      );

      // 3. Verify public display remains untouched: Queue item is pending, NOT displaying
      expect(queueItem.status, equals(QueueItemStatus.pending));
      expect(queueItem.activeDisplayStartedAt, isNull);
      expect(queueItem.claimedBy, isNull);

      // 4. Operator claims result
      final claimed = await queueService.claimQueueItem(
        queueItemId: queueItem.queueItemId,
        operatorUserId: 'op_vikram',
        operatorName: 'Vikram Display Specialist',
      );
      expect(claimed, isTrue);
      expect(queueService.currentItems.first.status, equals(QueueItemStatus.claimed));

      // 5. Operator prepares result with template and target screens
      final prepared = await queueService.prepareQueueItem(
        queueItemId: queueItem.queueItemId,
        template: ResultDisplayTemplate.heatResult,
        targetDisplayIds: ['disp_stadium_main', 'disp_secondary_track'],
        operatorUserId: 'op_vikram',
      );
      expect(prepared, isTrue);
      expect(queueService.currentItems.first.status, equals(QueueItemStatus.ready));

      // 6. Operator explicitly broadcasts the result
      final displayed = await queueService.displayQueueItem(
        queueItemId: queueItem.queueItemId,
        operatorUserId: 'op_vikram',
      );
      expect(displayed, isTrue);
      expect(queueService.currentItems.first.status, equals(QueueItemStatus.displaying));
      expect(queueService.currentItems.first.activeDisplayStartedAt, isNotNull);

      // 7. Verify device deliveries and render confirmations
      final deliveries = queueService.getDeviceDeliveries(queueItem.queueItemId);
      expect(deliveries.length, equals(2));
      expect(deliveries.every((d) => d.isRenderConfirmed), isTrue);

      // 8. Operator explicitly marks the display task as completed
      final completed = await queueService.markQueueItemCompleted(
        queueItemId: queueItem.queueItemId,
        operatorUserId: 'op_vikram',
      );
      expect(completed, isTrue);

      final finalItem = queueService.currentItems.first;
      expect(finalItem.status, equals(QueueItemStatus.completed));
      expect(finalItem.completedBy, equals('op_vikram'));
      expect(finalItem.completedAt, isNotNull);

      // 9. Verify transition history audit log
      final history = queueService.getHistory(queueItem.queueItemId);
      expect(history.length, greaterThanOrEqualTo(4));
      expect(history.any((h) => h.toStatus == QueueItemStatus.completed), isTrue);
    });

    // ------------------------------------------------------------------------
    // SCENARIO B: MULTIPLE HEATS INDEPENDENTLY MANAGED
    // ------------------------------------------------------------------------
    test('Scenario B — Multiple Heats: 6 heats enqueued, individually claimed and completed in preferred order', () async {
      for (int h = 1; h <= 6; h++) {
        final result = OfficialResult(
          id: 'res_heat_$h',
          raceId: 'race_200m',
          heatId: 'heat_$h',
          version: 1,
          refereeUserId: 'ref_1',
          refereeSignature: 'SIG',
          signedAt: DateTime.now(),
          rankings: [
            RankedAthlete(rank: 1, laneNumber: 4, bibNumber: '10$h', participantName: 'Runner $h', teamName: 'House', elapsedMillis: 22000 + h * 100, formattedTime: '22.${h}0s'),
          ],
        );

        await queueService.enqueueApprovedResult(
          organizationId: testOrgId,
          eventId: testEventId,
          categoryId: 'cat_open',
          categoryName: 'Open Men',
          raceId: 'race_200m',
          raceName: '200m Dash',
          heatId: 'heat_$h',
          heatNumber: h,
          officialResult: result,
        );
      }

      // Verify 6 pending queue items created
      expect(queueService.currentItems.length, equals(6));
      expect(queueService.currentItems.every((i) => i.status == QueueItemStatus.pending), isTrue);

      // Operator claims and displays Heat 3 first (custom order)
      final heat3Item = queueService.currentItems.firstWhere((i) => i.heatNumber == 3);
      await queueService.claimQueueItem(queueItemId: heat3Item.queueItemId, operatorUserId: 'op_1', operatorName: 'Op 1');
      await queueService.displayQueueItem(queueItemId: heat3Item.queueItemId, operatorUserId: 'op_1');
      await queueService.markQueueItemCompleted(queueItemId: heat3Item.queueItemId, operatorUserId: 'op_1');

      expect(queueService.currentItems.firstWhere((i) => i.heatNumber == 3).status, equals(QueueItemStatus.completed));
      // Remaining 5 heats remain in pending state
      expect(queueService.currentItems.where((i) => i.status == QueueItemStatus.pending).length, equals(5));
    });

    // ------------------------------------------------------------------------
    // SCENARIO C: MULTIPLE CATEGORIES SIMULTANEOUSLY WITHOUT MIXING
    // ------------------------------------------------------------------------
    test('Scenario C — Multiple Categories: Boys U16 and Girls U16 filtered and processed without cross-contamination', () async {
      // Ingest Boys U16
      await queueService.enqueueApprovedResult(
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_boys_u16',
        categoryName: 'Boys U16',
        raceId: 'race_100m_boys',
        raceName: '100m Boys',
        heatId: 'h1',
        heatNumber: 1,
        officialResult: OfficialResult(id: 'r_b1', raceId: 'race_100m_boys', heatId: 'h1', version: 1, refereeUserId: 'ref', refereeSignature: 's', signedAt: DateTime.now(), rankings: const []),
      );

      // Ingest Girls U16
      await queueService.enqueueApprovedResult(
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_girls_u16',
        categoryName: 'Girls U16',
        raceId: 'race_100m_girls',
        raceName: '100m Girls',
        heatId: 'h1',
        heatNumber: 1,
        officialResult: OfficialResult(id: 'r_g1', raceId: 'race_100m_girls', heatId: 'h1', version: 1, refereeUserId: 'ref', refereeSignature: 's', signedAt: DateTime.now(), rankings: const []),
      );

      final boysItems = queueService.currentItems.where((i) => i.categoryName == 'Boys U16').toList();
      final girlsItems = queueService.currentItems.where((i) => i.categoryName == 'Girls U16').toList();

      expect(boysItems.length, equals(1));
      expect(girlsItems.length, equals(1));
      expect(boysItems.first.raceName, equals('100m Boys'));
      expect(girlsItems.first.raceName, equals('100m Girls'));
    });

    // ------------------------------------------------------------------------
    // SCENARIO D: MULTIPLE DISPLAY DEVICES & DELIVERY EXCEPTION HANDLING
    // ------------------------------------------------------------------------
    test('Scenario D — Multi-Display Exceptions: Offline screen blocks completion unless explicitly acknowledged', () async {
      final item = await queueService.enqueueApprovedResult(
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_open',
        categoryName: 'Open',
        raceId: 'race_400m',
        raceName: '400m Run',
        heatId: 'h1',
        heatNumber: 1,
        officialResult: OfficialResult(id: 'r1', raceId: 'race_400m', heatId: 'h1', version: 1, refereeUserId: 'ref', refereeSignature: 's', signedAt: DateTime.now(), rankings: const []),
      );

      await queueService.claimQueueItem(queueItemId: item.queueItemId, operatorUserId: 'op_1', operatorName: 'Op 1');
      await queueService.displayQueueItem(
        queueItemId: item.queueItemId,
        operatorUserId: 'op_1',
        targetDeviceIds: ['disp_main_led', 'disp_vip_lounge', 'disp_gate_screen'],
      );

      // Simulate Gate Screen dropping offline
      queueService.recordDeviceAcknowledgement(
        queueItemId: item.queueItemId,
        deviceId: 'disp_gate_screen',
        status: DeviceDeliveryStatus.offline,
        errorMessage: 'Connection timed out',
      );

      // Attempting to complete without acknowledging exception throws DeliveryException
      expect(
        () => queueService.markQueueItemCompleted(queueItemId: item.queueItemId, operatorUserId: 'op_1', acknowledgeExceptions: false),
        throwsA(isA<DeliveryException>()),
      );

      // When operator explicitly acknowledges the delivery exception, completion succeeds
      final completedWithAck = await queueService.markQueueItemCompleted(
        queueItemId: item.queueItemId,
        operatorUserId: 'op_1',
        acknowledgeExceptions: true,
      );
      expect(completedWithAck, isTrue);
      expect(queueService.currentItems.first.status, equals(QueueItemStatus.completed));
    });

    // ------------------------------------------------------------------------
    // SCENARIO E: MULTIPLE OPERATORS CLAIM CONTENTION
    // ------------------------------------------------------------------------
    test('Scenario E — Multiple Operators Contention: Second operator cannot claim already claimed item', () async {
      final item = await queueService.enqueueApprovedResult(
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_open',
        categoryName: 'Open',
        raceId: 'race_100m',
        raceName: '100m',
        heatId: 'h1',
        heatNumber: 1,
        officialResult: OfficialResult(id: 'r1', raceId: 'race_100m', heatId: 'h1', version: 1, refereeUserId: 'ref', refereeSignature: 's', signedAt: DateTime.now(), rankings: const []),
      );

      // Operator 1 claims item
      final op1Claim = await queueService.claimQueueItem(
        queueItemId: item.queueItemId,
        operatorUserId: 'op_vikram',
        operatorName: 'Vikram',
      );
      expect(op1Claim, isTrue);

      // Operator 2 attempts to claim same item
      final op2Claim = await queueService.claimQueueItem(
        queueItemId: item.queueItemId,
        operatorUserId: 'op_ananya',
        operatorName: 'Ananya',
      );
      expect(op2Claim, isFalse, reason: 'Claim contention must prevent double-claiming of queue items');
    });

    // ------------------------------------------------------------------------
    // SCENARIO F: RESULT CORRECTION WORKFLOW
    // ------------------------------------------------------------------------
    test('Scenario F — Result Correction: Invalidation of V1 and enqueuing of V2 with high priority', () async {
      // Ingest Version 1
      final v1Item = await queueService.enqueueApprovedResult(
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_open',
        categoryName: 'Open',
        raceId: 'race_100m',
        raceName: '100m Sprint',
        heatId: 'h1',
        heatNumber: 1,
        officialResult: OfficialResult(id: 'res_v1', raceId: 'race_100m', heatId: 'h1', version: 1, refereeUserId: 'ref', refereeSignature: 's', signedAt: DateTime.now(), rankings: const [
          RankedAthlete(rank: 1, laneNumber: 4, bibNumber: '101', participantName: 'Arjun', teamName: 'T', elapsedMillis: 11450, formattedTime: '11.45s'),
        ]),
      );

      expect(v1Item.status, equals(QueueItemStatus.pending));

      // Referee issues corrected Version 2 after protest
      final v2QueueItem = ResultDisplayQueueItem(
        queueItemId: 'rdq_${testEventId}_race_100m_h1_v2',
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_open',
        categoryName: 'Open',
        raceId: 'race_100m',
        raceName: '100m Sprint',
        heatId: 'h1',
        heatNumber: 1,
        resultId: 'res_v2',
        resultVersion: 2,
        winnerName: 'Rahul (Amended)',
        winnerBib: '102',
        winnerTimeFormatted: '11.43s',
        submittedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await queueService.handleResultCorrection(
        previousQueueItemId: v1Item.queueItemId,
        newVersionItem: v2QueueItem,
        correctionReason: 'Torso alignment adjusted under WA TR19.2',
      );

      // Verify V1 was cancelled and V2 is pending with HIGH priority
      final items = queueService.currentItems;
      final oldItem = items.firstWhere((i) => i.queueItemId == v1Item.queueItemId);
      final newItem = items.firstWhere((i) => i.queueItemId == v2QueueItem.queueItemId);

      expect(oldItem.status, equals(QueueItemStatus.cancelled));
      expect(oldItem.holdReason, contains('SUPERSEDED_BY_CORRECTION_V2'));

      expect(newItem.status, equals(QueueItemStatus.pending));
      expect(newItem.priority, equals(QueuePriority.high));
      expect(newItem.winnerName, equals('Rahul (Amended)'));
    });

    // ------------------------------------------------------------------------
    // SCENARIO G: NETWORK RECONCILIATION
    // ------------------------------------------------------------------------
    test('Scenario G — Network Interruption & Delivery Reconciliation', () async {
      final item = await queueService.enqueueApprovedResult(
        organizationId: testOrgId,
        eventId: testEventId,
        categoryId: 'cat_open',
        categoryName: 'Open',
        raceId: 'race_100m',
        raceName: '100m',
        heatId: 'h1',
        heatNumber: 1,
        officialResult: OfficialResult(id: 'r1', raceId: 'race_100m', heatId: 'h1', version: 1, refereeUserId: 'ref', refereeSignature: 's', signedAt: DateTime.now(), rankings: const []),
      );

      await queueService.claimQueueItem(queueItemId: item.queueItemId, operatorUserId: 'op_1', operatorName: 'Op 1');
      await queueService.prepareQueueItem(
        queueItemId: item.queueItemId,
        template: ResultDisplayTemplate.heatResult,
        targetDisplayIds: ['disp_1'],
        operatorUserId: 'op_1',
      );

      // Simulate broadcast started during intermittent connection
      await queueService.displayQueueItem(queueItemId: item.queueItemId, operatorUserId: 'op_1');
      // Set delivery status to pending (waiting for ack)
      queueService.recordDeviceAcknowledgement(queueItemId: item.queueItemId, deviceId: 'disp_1', status: DeviceDeliveryStatus.pending);

      final unconfirmedDeliveries = queueService.getDeviceDeliveries(item.queueItemId);
      expect(unconfirmedDeliveries.first.status, equals(DeviceDeliveryStatus.pending));

      // Network reconnects and display confirms rendering
      queueService.recordDeviceAcknowledgement(queueItemId: item.queueItemId, deviceId: 'disp_1', status: DeviceDeliveryStatus.rendered);

      final reconciledDeliveries = queueService.getDeviceDeliveries(item.queueItemId);
      expect(reconciledDeliveries.first.status, equals(DeviceDeliveryStatus.rendered));
      expect(reconciledDeliveries.first.isRenderConfirmed, isTrue);

      // Now completes smoothly
      final completed = await queueService.markQueueItemCompleted(queueItemId: item.queueItemId, operatorUserId: 'op_1');
      expect(completed, isTrue);
    });
  });
}
