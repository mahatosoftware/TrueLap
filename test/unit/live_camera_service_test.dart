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
  });
}
