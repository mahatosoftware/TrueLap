import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';

void main() {
  group('CameraRecordingService Unit Tests', () {
    late CameraRecordingService recordingService;

    setUp(() {
      const profile = CameraHardwareProfile(
        cameraId: 'cam_rear_sony_imx',
        modelName: 'Sony IMX Sensor',
        supportedResolutions: ['1080p', '4K', '720p'],
        supportedFrameRates: [60, 120], // 240 is NOT supported on this hardware!
        supportsExposureLock: true,
        supportsFocusLock: true,
      );
      recordingService = CameraRecordingService(hardwareProfile: profile);
    });

    test('Enforces true hardware limits and rejects unsupported frame rates', () {
      // User or system requests 240 FPS
      final session = recordingService.startRecording(
        raceId: 'race_100m',
        heatId: 'heat_1',
        perspective: CameraPerspective.finishLineSide,
        requestedFps: 240, // Unsupported!
      );

      // System must clamp to validated hardware max FPS (120), never falsely advertising 240
      expect(session.configuredFps, equals(120));
      expect(session.state, equals(VideoRecordingState.bufferingPreRace));
      expect(session.storeLocallyOnly, isTrue);
      expect(session.localFilePath, contains('/storage/truelap/'));
    });

    test('Validates storage capacity and flags warning if below safe threshold', () {
      // 1.5 GB free space (< 2 GB minimum threshold)
      final lowStorageResult = recordingService.validateStorage(
        freeSpaceBytes: (1.5 * 1024 * 1024 * 1024).round(),
        targetFps: 120,
      );
      expect(lowStorageResult.isStorageAdequate, isFalse);
      expect(lowStorageResult.warningMessage, isNotNull);

      // 10 GB free space (adequate)
      final adequateStorageResult = recordingService.validateStorage(
        freeSpaceBytes: 10 * 1024 * 1024 * 1024,
        targetFps: 120,
      );
      expect(adequateStorageResult.isStorageAdequate, isTrue);
      expect(adequateStorageResult.warningMessage, isNull);
      expect(adequateStorageResult.estimatedAvailableMinutes, greaterThanOrEqualTo(40));
    });

    test('Transitions through recording lifecycle and computes SHA-256 evidence hash', () {
      recordingService.startRecording(
        raceId: 'race_100m',
        heatId: 'heat_1',
        perspective: CameraPerspective.finishLineSide,
        requestedFps: 120,
      );

      // T0 start marker fired
      final t0 = DateTime.now().microsecondsSinceEpoch;
      recordingService.markStartEvent(t0);
      expect(recordingService.activeSession!.state, equals(VideoRecordingState.recordingRace));
      expect(recordingService.activeSession!.t0StartEventMicros, equals(t0));

      // Finish marker
      final tFinish = t0 + (11420 * 1000);
      recordingService.markFinishEvent(tFinish);
      expect(recordingService.activeSession!.state, equals(VideoRecordingState.recordingPostFinish));

      // Stop recording
      final stoppedSession = recordingService.stopRecording();
      expect(stoppedSession.state, equals(VideoRecordingState.stopped));
      expect(stoppedSession.sha256Hash, isNotNull);
      expect(stoppedSession.sha256Hash!.length, equals(64)); // Valid SHA-256 hex string
    });

    test('ResumableEvidenceUploader pauses and resumes chunked upload stream', () async {
      final uploader = ResumableEvidenceUploader(chunkSize: 1024 * 1024); // 1 MB chunk
      const totalBytes = 5 * 1024 * 1024; // 5 MB file

      final stream = uploader.uploadEvidenceStream(totalBytes: totalBytes);
      final progresses = <UploadProgress>[];

      await for (final progress in stream) {
        progresses.add(progress);
        if (progress.uploadedBytes == 2 * 1024 * 1024) {
          uploader.pause();
          expect(uploader.isPaused, isTrue);
          // Resume after small delay
          Future.delayed(const Duration(milliseconds: 50), () => uploader.resume());
        }
      }

      expect(progresses.last.isComplete, isTrue);
      expect(progresses.last.uploadedBytes, equals(totalBytes));
      expect(progresses.last.progressFraction, equals(1.0));
    });
  });
}
