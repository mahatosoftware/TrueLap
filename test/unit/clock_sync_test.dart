import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/sync/clock_synchronizer.dart';

void main() {
  group('ClockSynchronizer Unit Tests', () {
    late ClockSynchronizer synchronizer;

    setUp(() {
      synchronizer = ClockSynchronizer();
    });

    test('Computes exact offset and RTT for symmetric delays', () {
      // Slave sends at T1 = 1000
      // Master receives at T2 = 1050 (offset = +40, delay = 10)
      // Master sends at T3 = 1060
      // Slave receives at T4 = 1080 (delay = 10)
      // Expected RTT = (1080 - 1000) - (1060 - 1050) = 80 - 10 = 70 micros
      // Expected offset = ((1050 - 1000) + (1060 - 1080)) / 2 = (50 - 20) / 2 = +15 micros
      final sample = const SyncSample(
        t1: 1000,
        t2: 1050,
        t3: 1060,
        t4: 1080,
      );

      expect(sample.roundTripTimeMicros, equals(70));
      expect(sample.offsetMicros, equals(15.0));
      expect(sample.uncertaintyMicros, equals(35.0));
    });

    test('Filters out large Wi-Fi jitter outliers', () {
      // Add 4 good low-latency samples (RTT ~ 2000 micros = 2ms)
      for (int i = 0; i < 4; i++) {
        synchronizer.addSample(SyncSample(
          t1: 1000000 + (i * 50000),
          t2: 1001000 + (i * 50000), // +1000 offset
          t3: 1001050 + (i * 50000),
          t4: 1002050 + (i * 50000), // RTT = 1000 micros
        ));
      }

      // Add a spiked outlier with RTT = 15000 micros due to packet drop
      synchronizer.addSample(const SyncSample(
        t1: 2000000,
        t2: 2007000,
        t3: 2007050,
        t4: 2015050, // RTT = 15000 micros
      ));

      final result = synchronizer.computeSynchronization();
      expect(result.validSampleCount, equals(4)); // Outlier rejected!
      expect(result.uncertaintyMillis, lessThanOrEqualTo(1.0));
      expect(result.isReliable, isTrue);
    });

    test('Detects close finish uncertainty overlap correctly', () {
      // Runner 1: 11.42s (11420 ms) with +/- 15ms uncertainty [11405, 11435]
      // Runner 2: 11.44s (11440 ms) with +/- 15ms uncertainty [11425, 11455]
      // Overlap [11425, 11435] != empty -> Must flag review!
      final overlap = ClockSynchronizer.hasCloseFinishOverlap(
        timeMillisA: 11420,
        uncertaintyA: 15.0,
        timeMillisB: 11440,
        uncertaintyB: 15.0,
      );
      expect(overlap, isTrue);

      // Clear separation: Runner 1: 11.42s vs Runner 2: 11.55s
      final clearSeparation = ClockSynchronizer.hasCloseFinishOverlap(
        timeMillisA: 11420,
        uncertaintyA: 15.0,
        timeMillisB: 11550,
        uncertaintyB: 15.0,
      );
      expect(clearSeparation, isFalse);
    });
  });
}
