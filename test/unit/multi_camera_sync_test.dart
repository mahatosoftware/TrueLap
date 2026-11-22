import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';

void main() {
  group('MultiCameraSyncEngine Unit Tests', () {
    late MultiCameraSyncEngine syncEngine;

    setUp(() {
      syncEngine = MultiCameraSyncEngine();

      // Camera A: Finish Side (120 FPS, offset = 0, uncertainty = 0.8ms)
      syncEngine.registerCamera(const SynchronizedCameraStream(
        cameraId: 'cam_a_side',
        cameraName: 'Camera A (Finish Side)',
        perspective: CameraPerspective.finishLineSide,
        fps: 120,
        resolution: '1080p',
        localVideoPath: '/storage/cam_a.mp4',
        t0StartMicros: 1740000000000,
        clockOffsetMicros: 0.0,
        syncUncertaintyMillis: 0.8,
      ));

      // Camera B: Finish Frontal Bib (60 FPS, offset = +500 micros, uncertainty = 1.2ms)
      syncEngine.registerCamera(const SynchronizedCameraStream(
        cameraId: 'cam_b_front',
        cameraName: 'Camera B (Finish Frontal)',
        perspective: CameraPerspective.finishLineFrontal,
        fps: 60,
        resolution: '1080p',
        localVideoPath: '/storage/cam_b.mp4',
        t0StartMicros: 1740000000500,
        clockOffsetMicros: 500.0,
        syncUncertaintyMillis: 1.2,
      ));
    });

    test('Computes linked frames accurately across different frame rates', () {
      // At elapsed 11.420 seconds (11420 ms):
      // Cam A (120 fps): (11420 * 120) / 1000 = 1370.4 -> frame 1370
      // Cam B (60 fps): (11420 * 60) / 1000 = 685.2 -> frame 685
      final linkedFrames = syncEngine.getLinkedFrames(11420);

      expect(linkedFrames['cam_a_side'], equals(1370));
      expect(linkedFrames['cam_b_front'], equals(685));
    });

    test('Tracks maximum synchronization uncertainty across all active cameras', () {
      expect(syncEngine.maxUncertaintyMillis, equals(1.2));
    });

    test('Switches primary and secondary cameras smoothly', () {
      expect(syncEngine.primaryCamera?.cameraId, equals('cam_a_side'));

      syncEngine.selectPrimaryCamera('cam_b_front');
      expect(syncEngine.primaryCamera?.cameraId, equals('cam_b_front'));

      syncEngine.selectSecondaryCamera('cam_a_side');
      expect(syncEngine.secondaryCamera?.cameraId, equals('cam_a_side'));
    });
  });
}
