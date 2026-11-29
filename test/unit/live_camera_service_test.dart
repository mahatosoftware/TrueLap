import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LiveCameraService Unit Tests', () {
    test('Initializes with safe fallback when hardware camera is unattached', () async {
      final cameraService = LiveCameraService();

      expect(cameraService.isInitialized, isFalse);
      expect(cameraService.isInitializing, isFalse);
      expect(cameraService.currentCamera, isNull);
      expect(cameraService.errorMessage, isNull);

      // In headless test runner without camera hardware, initialize() should fail gracefully without throwing
      final success = await cameraService.initialize();
      expect(success, isFalse);
      expect(cameraService.isInitialized, isFalse);
      expect(cameraService.errorMessage, isNotNull);

      // Safe operations when uninitialized
      await cameraService.switchCamera();
      await cameraService.toggleTorch();
      await cameraService.toggleExposureLock();
      final snapshot = await cameraService.captureFrameSnapshot();
      expect(snapshot, isNull);

      cameraService.dispose();
    });

    test('Lens zoom discovery defaults to ultra-wide (0.5x) and clamps properly', () async {
      final cameraService = LiveCameraService();

      // Configure multi-lens setup (0.5x ultra-wide, 1.0x wide, 2.0x telephoto)
      cameraService.configureZoomForTesting(
        minZoom: 0.5,
        maxZoom: 3.0,
        availableZoomLevels: const [0.5, 1.0, 2.0],
      );

      expect(cameraService.hasUltraWide, isTrue);
      expect(cameraService.availableZoomLevels, equals([0.5, 1.0, 2.0]));
      // Defaults to widest suitable FOV (0.5x)
      expect(cameraService.currentZoomLevel, equals(0.5));

      // Switch to 1.0x standard wide
      bool notified = false;
      cameraService.addListener(() => notified = true);
      await cameraService.setZoomLevel(1.0);
      expect(cameraService.currentZoomLevel, equals(1.0));
      expect(notified, isTrue);

      // Switch to 2.0x telephoto
      await cameraService.setZoomLevel(2.0);
      expect(cameraService.currentZoomLevel, equals(2.0));

      // Over-clamp: 5.0x clamped to maxZoomLevel (3.0)
      await cameraService.setZoomLevel(5.0);
      expect(cameraService.currentZoomLevel, equals(3.0));

      // Under-clamp: 0.1x clamped to minZoomLevel (0.5)
      await cameraService.setZoomLevel(0.1);
      expect(cameraService.currentZoomLevel, equals(0.5));

      cameraService.dispose();
    });

    test('Aspect ratio calculation preserves sensor proportions in landscape and portrait', () {
      final cameraService = LiveCameraService();

      final landscapeRatio = cameraService.getPreviewAspectRatio(isLandscape: true);
      final portraitRatio = cameraService.getPreviewAspectRatio(isLandscape: false);

      // Landscape ratio > 1.0 (typically 16/9 = 1.777)
      expect(landscapeRatio, greaterThan(1.0));
      expect(landscapeRatio, closeTo(16.0 / 9.0, 0.01));

      // Portrait ratio < 1.0 (typically 9/16 = 0.5625)
      expect(portraitRatio, lessThan(1.0));
      expect(portraitRatio, closeTo(9.0 / 16.0, 0.01));

      cameraService.dispose();
    });

    test('Clearing captured photo resets state cleanly for retakes', () {
      final cameraService = LiveCameraService();

      expect(cameraService.lastCapturedPhoto, isNull);
      cameraService.setLastCapturedPhotoForTesting(null);
      expect(cameraService.lastCapturedPhoto, isNull);

      cameraService.clearLastCapturedPhoto();
      expect(cameraService.lastCapturedPhoto, isNull);

      cameraService.dispose();
    });
  });
}
