import 'package:truelap/features/camera_evidence/camera_recording_service.dart';

class SynchronizedCameraStream {
  final String cameraId;
  final String cameraName;
  final CameraPerspective perspective;
  final int fps;
  final String resolution;
  final String localVideoPath;
  final int t0StartMicros;
  final double clockOffsetMicros;
  final double syncUncertaintyMillis;

  const SynchronizedCameraStream({
    required this.cameraId,
    required this.cameraName,
    required this.perspective,
    required this.fps,
    required this.resolution,
    required this.localVideoPath,
    required this.t0StartMicros,
    required this.clockOffsetMicros,
    required this.syncUncertaintyMillis,
  });

  /// Computes the exact frame index for a given master elapsed time
  int getFrameIndexForElapsed(int elapsedMillis) {
    if (elapsedMillis < 0) return 0;
    // elapsedMillis * fps / 1000
    return (elapsedMillis * fps) ~/ 1000;
  }

  /// Computes elapsed milliseconds corresponding to a specific frame index
  int getElapsedMillisForFrame(int frameIndex) {
    if (frameIndex <= 0) return 0;
    return (frameIndex * 1000) ~/ fps;
  }
}

class MultiCameraSyncEngine {
  final List<SynchronizedCameraStream> _cameras = [];
  String? _selectedPrimaryCameraId;
  String? _selectedSecondaryCameraId;

  List<SynchronizedCameraStream> get cameras => List.unmodifiable(_cameras);
  String? get primaryCameraId => _selectedPrimaryCameraId;
  String? get secondaryCameraId => _selectedSecondaryCameraId;

  void registerCamera(SynchronizedCameraStream camera) {
    _cameras.removeWhere((c) => c.cameraId == camera.cameraId);
    _cameras.add(camera);
    if (_selectedPrimaryCameraId == null) {
      _selectedPrimaryCameraId = camera.cameraId;
    }
  }

  void selectPrimaryCamera(String cameraId) {
    if (_cameras.any((c) => c.cameraId == cameraId)) {
      _selectedPrimaryCameraId = cameraId;
    }
  }

  void selectSecondaryCamera(String? cameraId) {
    _selectedSecondaryCameraId = cameraId;
  }

  SynchronizedCameraStream? get primaryCamera {
    if (_selectedPrimaryCameraId == null) return null;
    try {
      return _cameras.firstWhere((c) => c.cameraId == _selectedPrimaryCameraId);
    } catch (_) {
      return null;
    }
  }

  SynchronizedCameraStream? get secondaryCamera {
    if (_selectedSecondaryCameraId == null) return null;
    try {
      return _cameras.firstWhere((c) => c.cameraId == _selectedSecondaryCameraId);
    } catch (_) {
      return null;
    }
  }

  /// Calculates synchronized frame positions across all cameras for a single master elapsed time
  Map<String, int> getLinkedFrames(int masterElapsedMillis) {
    final Map<String, int> frameMap = {};
    for (final cam in _cameras) {
      frameMap[cam.cameraId] = cam.getFrameIndexForElapsed(masterElapsedMillis);
    }
    return frameMap;
  }

  /// Maximum synchronization uncertainty across all active cameras
  double get maxUncertaintyMillis {
    if (_cameras.isEmpty) return 0.0;
    return _cameras
        .map((c) => c.syncUncertaintyMillis)
        .reduce((a, b) => a > b ? a : b);
  }
}
