import 'dart:math';

class SyncSample {
  final int t1; // Client send time (monotonic micros)
  final int t2; // Server receive time (monotonic micros)
  final int t3; // Server send time (monotonic micros)
  final int t4; // Client receive time (monotonic micros)

  const SyncSample({
    required this.t1,
    required this.t2,
    required this.t3,
    required this.t4,
  });

  // Round-trip time: RTT = (T4 - T1) - (T3 - T2)
  int get roundTripTimeMicros => (t4 - t1) - (t3 - t2);

  // Clock offset: theta = ((T2 - T1) + (T3 - T4)) / 2
  double get offsetMicros => ((t2 - t1) + (t3 - t4)) / 2.0;

  // Maximum uncertainty of this single probe: epsilon = RTT / 2
  double get uncertaintyMicros => roundTripTimeMicros / 2.0;
}

class ClockSyncResult {
  final double offsetMillis;
  final double uncertaintyMillis;
  final double driftPpm;
  final int validSampleCount;
  final bool isReliable;

  const ClockSyncResult({
    required this.offsetMillis,
    required this.uncertaintyMillis,
    required this.driftPpm,
    required this.validSampleCount,
    required this.isReliable,
  });
}

class ClockSynchronizer {
  final List<SyncSample> _samples = [];
  double _lastOffsetMicros = 0.0;
  int _lastSyncEpochMicros = 0;
  double _driftRate = 0.0; // drift in micros per microsecond (ppm = driftRate * 1e6)

  static const double maxAcceptableUncertaintyMillis = 2.0;
  static const int minRequiredSamples = 4;

  void addSample(SyncSample sample) {
    _samples.add(sample);
  }

  void clearSamples() {
    _samples.clear();
  }

  List<SyncSample> get rawSamples => List.unmodifiable(_samples);

  ClockSyncResult computeSynchronization() {
    if (_samples.isEmpty) {
      return const ClockSyncResult(
        offsetMillis: 0.0,
        uncertaintyMillis: 999.0,
        driftPpm: 0.0,
        validSampleCount: 0,
        isReliable: false,
      );
    }

    if (_samples.length == 1) {
      final s = _samples.first;
      return ClockSyncResult(
        offsetMillis: s.offsetMicros / 1000.0,
        uncertaintyMillis: s.uncertaintyMicros / 1000.0,
        driftPpm: 0.0,
        validSampleCount: 1,
        isReliable: (s.uncertaintyMicros / 1000.0) <= maxAcceptableUncertaintyMillis,
      );
    }

    // Step 1: Calculate median RTT for outlier filtering
    final rtts = _samples.map((s) => s.roundTripTimeMicros).toList()..sort();
    final medianRtt = rtts[rtts.length ~/ 2];

    // Step 2: Outlier rejection - discard samples with RTT > 1.5 * medianRtt
    final validSamples = _samples.where((s) {
      // Must have positive RTT and be within 1.5 * median
      return s.roundTripTimeMicros > 0 && s.roundTripTimeMicros <= (1.5 * medianRtt);
    }).toList();

    final filteredSamples = validSamples.isEmpty ? _samples : validSamples;

    // Step 3: Compute weighted average offset based on inverse RTT (lower RTT = higher confidence)
    double weightedOffsetSum = 0.0;
    double weightSum = 0.0;
    int minRtt = filteredSamples.first.roundTripTimeMicros;

    for (final s in filteredSamples) {
      final weight = 1.0 / max(1.0, s.roundTripTimeMicros.toDouble());
      weightedOffsetSum += s.offsetMicros * weight;
      weightSum += weight;
      if (s.roundTripTimeMicros < minRtt) {
        minRtt = s.roundTripTimeMicros;
      }
    }

    final estimatedOffsetMicros = weightedOffsetSum / weightSum;
    final boundedUncertaintyMicros = minRtt / 2.0;

    // Step 4: Drift estimation over time
    final currentEpoch = filteredSamples.last.t4;
    if (_lastSyncEpochMicros > 0 && currentEpoch > _lastSyncEpochMicros) {
      final deltaT = currentEpoch - _lastSyncEpochMicros;
      final deltaOffset = estimatedOffsetMicros - _lastOffsetMicros;
      _driftRate = deltaOffset / deltaT;
    }
    _lastOffsetMicros = estimatedOffsetMicros;
    _lastSyncEpochMicros = currentEpoch;

    final offsetMs = estimatedOffsetMicros / 1000.0;
    final uncertaintyMs = boundedUncertaintyMicros / 1000.0;
    final driftPpm = _driftRate * 1e6;

    final isReliable = filteredSamples.length >= minRequiredSamples &&
        uncertaintyMs <= maxAcceptableUncertaintyMillis;

    return ClockSyncResult(
      offsetMillis: offsetMs,
      uncertaintyMillis: uncertaintyMs,
      driftPpm: driftPpm,
      validSampleCount: filteredSamples.length,
      isReliable: isReliable,
    );
  }

  // Adjust a local slave monotonic timestamp to master clock domain
  int toMasterTime(int localMonotonicMicros, double offsetMicros) {
    return (localMonotonicMicros + offsetMicros).round();
  }

  // Close finish detection: tests if two elapsed times overlap within confidence bounds
  static bool hasCloseFinishOverlap({
    required int timeMillisA,
    required double uncertaintyA,
    required int timeMillisB,
    required double uncertaintyB,
    double safetyMultiplier = 1.0,
  }) {
    final effectiveUncertaintyA = uncertaintyA * safetyMultiplier;
    final effectiveUncertaintyB = uncertaintyB * safetyMultiplier;

    final lowerA = timeMillisA - effectiveUncertaintyA;
    final upperA = timeMillisA + effectiveUncertaintyA;
    final lowerB = timeMillisB - effectiveUncertaintyB;
    final upperB = timeMillisB + effectiveUncertaintyB;

    // Overlap occurs if intervals intersect
    return !(upperA < lowerB || upperB < lowerA);
  }
}
