import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/photo_finish/motion_playback_controller.dart';

void main() {
  group('MotionPlaybackController Unit Tests', () {
    late MotionPlaybackController controller;

    setUp(() {
      // 120 FPS camera, T0 at frame 0, base finish at frame 1370 (11.416s)
      controller = MotionPlaybackController(
        totalFrames: 2400,
        fps: 120,
        t0StartFrame: 0,
        finishEstimateFrame: 1370,
        cameraId: 'cam_side_120fps',
        raceId: 'race_u16_100m',
        initialFrame: 1370,
      );
    });

    tearDown(() {
      controller.dispose();
    });

    test('Initializes with exact frame and calculated timecode', () {
      expect(controller.state.currentFrame, equals(1370));
      expect(controller.state.fps, equals(120));
      // 1370 frames @ 120fps = (1370 * 1000) ~/ 120 = 11416 ms = 11.416s
      expect(controller.state.timecode, equals('11.416'));
      expect(controller.state.isPlaying, isFalse);
    });

    test('Steps forward and backward 1 frame exactly without skipping', () {
      controller.stepFrame(1);
      expect(controller.state.currentFrame, equals(1371));
      expect(controller.state.timecode, equals('11.425'));

      controller.stepFrame(1);
      expect(controller.state.currentFrame, equals(1372));
      expect(controller.state.timecode, equals('11.433'));

      // Step back 1 frame
      controller.stepFrame(-1);
      expect(controller.state.currentFrame, equals(1371));

      // Step back 10 frames
      controller.stepFrame(-10);
      expect(controller.state.currentFrame, equals(1361));
    });

    test('Adjusts playback speed down to 0.1x for ultra-slow motion adjudication', () {
      controller.setPlaybackSpeed(0.1);
      expect(controller.state.playbackSpeed, equals(0.1));

      controller.setPlaybackSpeed(0.25);
      expect(controller.state.playbackSpeed, equals(0.25));

      controller.setPlaybackSpeed(1.0);
      expect(controller.state.playbackSpeed, equals(1.0));
    });

    test('Clamps zoom level between 1.0x and 5.0x', () {
      controller.setZoom(2.5);
      expect(controller.state.zoom, equals(2.5));

      // Attempt over-zoom
      controller.setZoom(10.0);
      expect(controller.state.zoom, equals(5.0));

      // Attempt negative zoom
      controller.setZoom(0.5);
      expect(controller.state.zoom, equals(1.0));
    });
  });
}
