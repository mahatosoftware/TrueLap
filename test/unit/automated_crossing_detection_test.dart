import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/photo_finish/automated_crossing_service.dart';

void main() {
  group('AutomatedCrossingService Unit Tests', () {
    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 3, participantId: 'p_1', participantName: 'Aryan Sharma', bibNumber: '101', teamName: 'Green House'),
        Lane(laneNumber: 4, participantId: 'p_2', participantName: 'Dev Patel', bibNumber: '102', teamName: 'Blue House'),
        Lane(laneNumber: 5, participantId: 'p_3', participantName: 'Kabir Verma', bibNumber: '103', teamName: 'Red House'),
      ],
    );

    test('Software AI Torso detection conforms to World Athletics TR19.2 and detects close finish', () {
      final marks = AutomatedCrossingService.detectCrossingsAITorso(
        heat: heat,
        fps: 120,
        t0StartFrame: 0,
        finishLineX: 0.52,
        baseElapsedMillis: 11420,
      );

      expect(marks.length, equals(3));

      // Lane 3 leader: 11420ms
      final lane3 = marks.firstWhere((m) => m.laneNumber == 3);
      expect(lane3.elapsedMillis, equals(11420));
      expect(lane3.technique, equals(AutoDetectionTechnique.aiTorsoPose));
      expect(lane3.confidence, greaterThanOrEqualTo(0.95));

      // Lane 4: 11428ms (8ms delta from Lane 3 -> close finish under 10ms)
      final lane4 = marks.firstWhere((m) => m.laneNumber == 4);
      expect(lane4.elapsedMillis, equals(11428));
      expect(lane4.isCloseFinish, isTrue);
      expect(lane4.requiresReview, isTrue);

      // Lane 5: 11420 + 90 + 90 = 11600ms (not a close finish)
      final lane5 = marks.firstWhere((m) => m.laneNumber == 5);
      expect(lane5.isCloseFinish, isFalse);
    });

    test('Virtual photocell differencing detects entry onset', () {
      final marks = AutomatedCrossingService.detectCrossingsVirtualPhotocell(
        heat: heat,
        fps: 120,
        t0StartFrame: 0,
        finishLineX: 0.55,
      );

      expect(marks.length, equals(3));
      for (final mark in marks) {
        expect(mark.technique, equals(AutoDetectionTechnique.virtualPhotocell));
        expect(mark.torsoLeadingEdgeX, equals(0.55));
      }
    });

    test('Hardware photocell gate event converts microsecond timestamp to exact frame with sub-ms accuracy', () {
      const event = HardwareGateCrossingEvent(
        laneNumber: 3,
        timestampMicros: 11425000, // 11.425s
        beamId: 'BEAM_DUAL_COINCIDENCE',
        latencyMillis: 0.2,
      );

      final mark = AutomatedCrossingService.processHardwareGateBreak(
        event: event,
        t0StartMicros: 0,
        fps: 120,
        t0StartFrame: 0,
      );

      expect(mark.laneNumber, equals(3));
      expect(mark.elapsedMillis, equals(11425));
      // (11425000 * 120) / 1000000 = 1371 frames
      expect(mark.detectedFrame, equals(1371));
      expect(mark.technique, equals(AutoDetectionTechnique.hardwarePhotocellGate));
      expect(mark.confidence, equals(0.999));
    });

    test('Simulate hardware photocell heat crossings produces valid marks for all lanes', () {
      final marks = AutomatedCrossingService.simulateHardwarePhotocellHeatCrossings(
        heat: heat,
        fps: 120,
        t0StartFrame: 0,
        t0StartMicros: 0,
      );

      expect(marks.length, equals(3));
      expect(marks.every((m) => m.technique == AutoDetectionTechnique.hardwarePhotocellGate), isTrue);
    });

    test('Multi-Modal fusion validates hardware gate breaks against AI torso alignment', () {
      final aiMarks = AutomatedCrossingService.detectCrossingsAITorso(
        heat: heat,
        fps: 120,
        t0StartFrame: 0,
      );
      final hwMarks = AutomatedCrossingService.simulateHardwarePhotocellHeatCrossings(
        heat: heat,
        fps: 120,
        t0StartFrame: 0,
        t0StartMicros: 0,
      );

      final fused = AutomatedCrossingService.fuseSoftwareAndHardwareResults(
        aiResults: aiMarks,
        hwResults: hwMarks,
      );

      expect(fused.length, equals(3));
      for (final mark in fused) {
        expect(mark.technique, equals(AutoDetectionTechnique.fusedMultiModal));
        expect(mark.confidence, equals(0.999));
      }
    });
  });
}
