import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/camera_evidence/video_timestamp_config.dart';

void main() {
  group('VideoTimestampOverlayConfig & Monotonic Recording Tests', () {
    test('formatDurationMillis formats HH:MM:SS.mmm accurately', () {
      expect(VideoTimestampOverlayConfig.formatDurationMillis(0), '00:00:00.000');
      expect(
        VideoTimestampOverlayConfig.formatDurationMillis(3661042),
        '01:01:01.042',
      );
      expect(VideoTimestampOverlayConfig.formatDurationMillis(-100), '00:00:00.000');
    });

    test('formatOverlayLines includes tournament, match, camera, wall clock, elapsed, and frame', () {
      const config = VideoTimestampOverlayConfig(
        tournamentName: 'State Track Meet',
        matchId: '100m-H2',
        cameraLabel: 'Inline Finish A',
        formatPreset: TimestampFormatPreset.fullWithMillis,
      );

      final wall = DateTime(2026, 11, 29, 9, 15, 30, 250);
      final lines = config.formatOverlayLines(
        wallClock: wall,
        recordingElapsedMillis: 4512,
        matchElapsedMillis: 12450,
        frameNumber: 135,
      );

      expect(lines.length, 3);
      expect(lines[0], 'TrueLap | State Track Meet | 100m-H2 | Inline Finish A');
      expect(lines[1], '2026-11-29 09:15:30.250');
      expect(lines[2], 'REC 00:00:04.512 | MATCH 00:00:12.450 | F#00135');
    });

    test('toJson and fromJson round-trip all fields', () {
      const original = VideoTimestampOverlayConfig(
        enabled: false,
        position: TimestampOverlayPosition.bottomRight,
        formatPreset: TimestampFormatPreset.matchAndTournament,
        fontSize: 18.0,
        textColor: Colors.amber,
        backgroundOpacity: 0.85,
        tournamentName: 'National Finals',
        matchId: 'FINAL-400',
        cameraLabel: 'Cam B',
        preserveOriginalUnmodified: false,
        burnFinishLine: true,
        finishLineX: 0.64,
      );

      final restored = VideoTimestampOverlayConfig.fromJson(original.toJson());
      expect(restored.enabled, false);
      expect(restored.position, TimestampOverlayPosition.bottomRight);
      expect(restored.formatPreset, TimestampFormatPreset.matchAndTournament);
      expect(restored.fontSize, 18.0);
      expect(restored.textColor.toARGB32(), Colors.amber.toARGB32());
      expect(restored.backgroundOpacity, 0.85);
      expect(restored.tournamentName, 'National Finals');
      expect(restored.matchId, 'FINAL-400');
      expect(restored.cameraLabel, 'Cam B');
      expect(restored.preserveOriginalUnmodified, false);
      expect(restored.burnFinishLine, true);
      expect(restored.finishLineX, 0.64);
    });

    test('LiveCameraService uses monotonic Stopwatch and persists overlay metadata', () async {
      final service = LiveCameraService();
      service.updateTimestampConfig(
        const VideoTimestampOverlayConfig(
          enabled: true,
          position: TimestampOverlayPosition.bottomLeft,
          tournamentName: 'City Athletics',
          matchId: 'M-200-1',
          cameraLabel: 'Finish Cam 1',
        ),
      );

      final started = await service.startVideoRecording(matchElapsedMillis: 5000);
      expect(started, isTrue);
      expect(service.isRecording, isTrue);
      expect(service.matchElapsedAtStartMillis, 5000);

      await Future<void>.delayed(const Duration(milliseconds: 35));
      expect(service.recordingElapsedMillis, greaterThanOrEqualTo(20));

      await service.stopVideoRecording(
        raceId: 'race_200',
        heatId: 'heat_1',
        discipline: '200m Sprint',
      );

      expect(service.isRecording, isFalse);
      final clip = service.lastRecordedClip;
      expect(clip, isNotNull);
      expect(clip!.matchId, 'M-200-1');
      expect(clip.tournamentName, 'City Athletics');
      expect(clip.cameraLabel, 'Finish Cam 1');
      expect(clip.hasBurnedTimestampOverlay, isTrue);
      expect(clip.timingPrecisionNote, isNotNull);
      expect(clip.durationMillis, greaterThanOrEqualTo(20));

      service.dispose();
    });
  });
}
