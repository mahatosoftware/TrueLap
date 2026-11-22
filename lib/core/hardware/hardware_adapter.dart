import 'dart:async';
import 'dart:math';

enum HardwareTriggerType {
  manualScreenTap,
  bleGun,
  esp32Gpio,
  audioThreshold,
}

abstract class StartTriggerSource {
  Stream<int> get onStartTriggered; // Emits monotonic start timestamp in microseconds
  Stream<int> get onRecallTriggered; // Emits false start recall timestamp
  Future<void> arm();
  Future<void> disarm();
}

abstract class FinishSensor {
  Stream<Map<String, dynamic>> get onLaneCrossing; // {lane: int, timestampMicros: int, confidence: double}
}

/// Production Mock Hardware Adapter for CI/CD, testing and development
class MockHardwareAdapter implements StartTriggerSource, FinishSensor {
  final _startController = StreamController<int>.broadcast();
  final _recallController = StreamController<int>.broadcast();
  final _finishController = StreamController<Map<String, dynamic>>.broadcast();

  bool _isArmed = false;
  bool get isArmed => _isArmed;

  @override
  Stream<int> get onStartTriggered => _startController.stream;

  @override
  Stream<int> get onRecallTriggered => _recallController.stream;

  @override
  Stream<Map<String, dynamic>> get onLaneCrossing => _finishController.stream;

  @override
  Future<void> arm() async {
    _isArmed = true;
  }

  @override
  Future<void> disarm() async {
    _isArmed = false;
  }

  /// Simulates a start gun firing at the given monotonic timestamp
  void simulateStartGunFired([int? monotonicMicros]) {
    final t0 = monotonicMicros ?? DateTime.now().microsecondsSinceEpoch;
    _startController.add(t0);
  }

  /// Simulates false-start recall siren
  void simulateFalseStartRecall([int? monotonicMicros]) {
    final tRecall = monotonicMicros ?? DateTime.now().microsecondsSinceEpoch;
    _recallController.add(tRecall);
  }

  /// Simulates an athlete breaking an infrared finish line beam
  void simulateFinishCrossing({
    required int laneNumber,
    required int elapsedMillisFromStart,
    required int t0Micros,
    double confidence = 0.98,
  }) {
    final crossingMicros = t0Micros + (elapsedMillisFromStart * 1000);
    _finishController.add({
      'lane': laneNumber,
      'timestampMicros': crossingMicros,
      'elapsedMillis': elapsedMillisFromStart,
      'confidence': confidence,
    });
  }

  /// Simulates an entire race with 8 runners according to preset scenario
  Future<void> runAutomatedRaceScenario({
    required int t0Micros,
    bool simulateCloseFinish = true,
  }) async {
    final random = Random(42);

    // Staggered finishes between 11.20s and 12.50s
    final baseTimes = [
      11420, // Lane 3
      simulateCloseFinish ? 11428 : 11650, // Lane 4: 8ms apart if close finish!
      11580, // Lane 2
      11720, // Lane 5
      11890, // Lane 6
      12050, // Lane 1
      12240, // Lane 7
      12480, // Lane 8
    ];

    final lanes = [3, 4, 2, 5, 6, 1, 7, 8];

    for (int i = 0; i < lanes.length; i++) {
      simulateFinishCrossing(
        laneNumber: lanes[i],
        elapsedMillisFromStart: baseTimes[i],
        t0Micros: t0Micros,
        confidence: 0.95 + (random.nextDouble() * 0.04),
      );
    }
  }

  void dispose() {
    _startController.close();
    _recallController.close();
    _finishController.close();
  }
}
