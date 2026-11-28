import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class RecordedRaceClip {
  final String recordingId;
  final String raceId;
  final String heatId;
  final String discipline;
  final String fileName;
  final String filePath;
  final DateTime recordedAt;
  final int durationMillis;
  final int fileSizeBytes;
  final String sha256Hash;
  final bool isSimulated;

  const RecordedRaceClip({
    required this.recordingId,
    required this.raceId,
    required this.heatId,
    required this.discipline,
    required this.fileName,
    required this.filePath,
    required this.recordedAt,
    required this.durationMillis,
    required this.fileSizeBytes,
    required this.sha256Hash,
    this.isSimulated = false,
  });

  Map<String, dynamic> toJson() => {
    'recordingId': recordingId,
    'raceId': raceId,
    'heatId': heatId,
    'discipline': discipline,
    'fileName': fileName,
    'filePath': filePath,
    'recordedAt': recordedAt.toIso8601String(),
    'durationMillis': durationMillis,
    'fileSizeBytes': fileSizeBytes,
    'sha256Hash': sha256Hash,
    'isSimulated': isSimulated,
  };

  factory RecordedRaceClip.fromJson(Map<String, dynamic> json) {
    return RecordedRaceClip(
      recordingId: json['recordingId'] as String? ?? '',
      raceId: json['raceId'] as String? ?? 'race_unknown',
      heatId: json['heatId'] as String? ?? 'heat_1',
      discipline: json['discipline'] as String? ?? 'Track Event',
      fileName: json['fileName'] as String? ?? 'recording.mp4',
      filePath: json['filePath'] as String? ?? '',
      recordedAt: DateTime.tryParse(json['recordedAt'] as String? ?? '') ?? DateTime.now(),
      durationMillis: (json['durationMillis'] as num?)?.toInt() ?? 0,
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
      sha256Hash: json['sha256Hash'] as String? ?? '',
      isSimulated: json['isSimulated'] as bool? ?? false,
    );
  }
}

/// LiveCameraService manages real device camera hardware for TrueLap
/// Photo-Finish and finish-line video adjudication.
///
/// Features:
/// - Camera discovery (in-line finish line lens, frontal bib lens, wide angle)
/// - High-FPS resolution preset selection
/// - Exposure and focus locking for high-speed motion
/// - High-speed local video recording with SHA-256 tamper evidence hash
/// - Remote T0 Auto-Arm / Auto-Stop capture window for unattended tripod use
/// - Real-time preview stream with graceful fallback for simulated environments
class LiveCameraService with ChangeNotifier {
  List<CameraDescription> _availableCameras = [];
  CameraController? _controller;
  bool _isInitialized = false;
  bool _isInitializing = false;
  String? _errorMessage;
  int _selectedCameraIndex = 0;
  bool _isTorchOn = false;
  bool _isExposureLocked = false;
  bool _isFocusLocked = false;
  bool _isRecording = false;
  bool _isAutoArmed = false;
  DateTime? _recordingStartedAt;
  XFile? _lastRecordedVideo;
  String? _lastVideoSha256;
  Timer? _autoStopTimer;
  final Directory? storageDirectoryOverride;
  static final List<RecordedRaceClip> _inMemoryFallbackClips = [];

  LiveCameraService({this.storageDirectoryOverride});

  List<CameraDescription> get cameras => _availableCameras;
  List<CameraDescription> get discoveredCameras => _availableCameras;
  CameraController? get controller => _controller;
  bool get isInitialized => _isInitialized && _controller != null && _controller!.value.isInitialized;
  bool get isInitializing => _isInitializing;
  String? get errorMessage => _errorMessage;
  int get selectedCameraIndex => _selectedCameraIndex;
  bool get isTorchOn => _isTorchOn;
  bool get isExposureLocked => _isExposureLocked;
  bool get isFocusLocked => _isFocusLocked;
  bool get isRecording => _isRecording;
  bool get isAutoArmed => _isAutoArmed;
  DateTime? get recordingStartedAt => _recordingStartedAt;
  XFile? get lastRecordedVideo => _lastRecordedVideo;
  String? get lastVideoSha256 => _lastVideoSha256;

  /// Recommended capture window based on track discipline distance.
  static Duration recommendedRecordWindowForDiscipline(String discipline) {
    final normalized = discipline.toLowerCase();
    if (normalized.contains('4x100')) return const Duration(seconds: 75);
    if (normalized.contains('4x400')) return const Duration(seconds: 270);
    if (normalized.contains('60m')) return const Duration(seconds: 20);
    if (normalized.contains('100m') || normalized.contains('110m')) {
      return const Duration(seconds: 30);
    }
    if (normalized.contains('200m')) return const Duration(seconds: 45);
    if (normalized.contains('400m')) return const Duration(seconds: 90);
    if (normalized.contains('800m')) return const Duration(seconds: 180);
    if (normalized.contains('1500m')) return const Duration(seconds: 360);
    return const Duration(seconds: 45);
  }

  CameraDescription? get currentCamera {
    if (_availableCameras.isEmpty || _selectedCameraIndex >= _availableCameras.length) {
      return null;
    }
    return _availableCameras[_selectedCameraIndex];
  }

  /// Initializes the device camera subsystem.
  /// Safely catches platform missing channel errors (e.g. running in unit tests or simulators).
  Future<bool> initialize({ResolutionPreset preset = ResolutionPreset.high}) async {
    if (_isInitializing) return false;
    _isInitializing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _availableCameras = await availableCameras();
      if (_availableCameras.isEmpty) {
        _errorMessage = 'No physical camera detected on this device.';
        _isInitialized = false;
        _isInitializing = false;
        notifyListeners();
        return false;
      }

      // Prioritize rear/back camera (typically mounted in-line with finish plane)
      int targetIndex = _availableCameras.indexWhere(
        (cam) => cam.lensDirection == CameraLensDirection.back,
      );
      if (targetIndex < 0) targetIndex = 0;
      _selectedCameraIndex = targetIndex;

      await _setupController(_availableCameras[_selectedCameraIndex], preset);
      _isInitialized = true;
      _isInitializing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Camera initialization failed: $e';
      _isInitialized = false;
      _isInitializing = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> _setupController(CameraDescription camera, ResolutionPreset preset) async {
    if (_controller != null) {
      await _controller!.dispose();
      _controller = null;
    }

    final newController = CameraController(
      camera,
      preset,
      enableAudio: false,
    );

    await newController.initialize();
    try {
      await newController.prepareForVideoRecording();
    } catch (_) {
      // Optional optimization; some platforms/simulators don't implement prepareForVideoRecording
    }
    _controller = newController;
  }

  /// Switches to the next available camera sensor (e.g., Back -> Front -> External)
  Future<void> switchCamera({ResolutionPreset preset = ResolutionPreset.high}) async {
    if (_availableCameras.length <= 1) return;

    _selectedCameraIndex = (_selectedCameraIndex + 1) % _availableCameras.length;
    _isInitializing = true;
    notifyListeners();

    try {
      await _setupController(_availableCameras[_selectedCameraIndex], preset);
      _isInitialized = true;
    } catch (e) {
      _errorMessage = 'Switch camera error: $e';
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  /// Toggles camera torch/flashlight for low-light or indoor track conditions
  Future<void> toggleTorch() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      final nextTorch = !_isTorchOn;
      await _controller!.setFlashMode(nextTorch ? FlashMode.torch : FlashMode.off);
      _isTorchOn = nextTorch;
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Torch toggle error: $e';
      notifyListeners();
    }
  }

  /// Locks exposure to prevent auto-exposure flicker when athletes sprint across the lens
  Future<void> toggleExposureLock() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      final nextLock = !_isExposureLocked;
      await _controller!.setExposureMode(
        nextLock ? ExposureMode.locked : ExposureMode.auto,
      );
      _isExposureLocked = nextLock;
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Exposure lock error: $e';
      notifyListeners();
    }
  }

  /// Locks focus on the finish line plane to prevent autofocus hunting when athletes cross
  Future<void> toggleFocusLock() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      final nextLock = !_isFocusLocked;
      await _controller!.setFocusMode(
        nextLock ? FocusMode.locked : FocusMode.auto,
      );
      _isFocusLocked = nextLock;
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Focus lock error: $e';
      notifyListeners();
    }
  }

  /// Arms or disarms the camera for hands-free remote T0 auto-recording
  void setAutoArmed(bool armed) {
    _isAutoArmed = armed;
    notifyListeners();
  }

  /// Starts local high-speed video recording for finish line adjudication
  Future<bool> startVideoRecording() async {
    if (_isRecording) return true;
    if (_controller == null || !_controller!.value.isInitialized) {
      // Allow simulated recording state tracking when hardware camera is unavailable
      _isRecording = true;
      _recordingStartedAt = DateTime.now();
      notifyListeners();
      return true;
    }
    try {
      await _controller!.startVideoRecording();
      _isRecording = true;
      _recordingStartedAt = DateTime.now();
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Start video recording error: $e';
      notifyListeners();
      return false;
    }
  }

  Future<Directory?> _resolveRecordingsDirectory() async {
    try {
      final baseDir = storageDirectoryOverride ??
          await getApplicationDocumentsDirectory().timeout(const Duration(milliseconds: 500));
      final recDir = Directory(p.join(baseDir.path, 'truelap_recordings'));
      if (!recDir.existsSync()) {
        recDir.createSync(recursive: true);
      }
      return recDir;
    } catch (_) {
      return null;
    }
  }

  /// Lists all locally persisted race video recordings (newest first).
  Future<List<RecordedRaceClip>> listSavedRecordings() async {
    final recDir = await _resolveRecordingsDirectory();
    if (recDir == null) {
      return List<RecordedRaceClip>.from(_inMemoryFallbackClips)
        ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    }

    final clips = <RecordedRaceClip>[];
    for (final entity in recDir.listSync()) {
      if (entity is File && entity.path.endsWith('.json')) {
        try {
          final raw = entity.readAsStringSync();
          final json = jsonDecode(raw) as Map<String, dynamic>;
          clips.add(RecordedRaceClip.fromJson(json));
        } catch (_) {}
      }
    }
    clips.sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return clips;
  }

  /// Deletes a saved recording and its metadata sidecar.
  Future<void> deleteRecording(RecordedRaceClip clip) async {
    _inMemoryFallbackClips.removeWhere((c) => c.recordingId == clip.recordingId);
    final recDir = await _resolveRecordingsDirectory();
    if (recDir == null) {
      notifyListeners();
      return;
    }

    try {
      final videoFile = File(clip.filePath);
      if (videoFile.existsSync()) {
        videoFile.deleteSync();
      }
      final metaFile = File(p.join(recDir.path, '${clip.recordingId}.json'));
      if (metaFile.existsSync()) {
        metaFile.deleteSync();
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _persistClipMetadata(RecordedRaceClip clip) async {
    final recDir = await _resolveRecordingsDirectory();
    if (recDir == null) {
      _inMemoryFallbackClips.insert(0, clip);
      return;
    }
    final metaFile = File(p.join(recDir.path, '${clip.recordingId}.json'));
    metaFile.writeAsStringSync(jsonEncode(clip.toJson()));
  }

  /// Stops local high-speed video recording and computes SHA-256 tamper hash
  Future<XFile?> stopVideoRecording({
    String raceId = 'race_active',
    String heatId = 'heat_1',
    String discipline = 'Track Event',
  }) async {
    _autoStopTimer?.cancel();
    _autoStopTimer = null;

    if (!_isRecording) return null;

    final startedAt = _recordingStartedAt ?? DateTime.now();
    final now = DateTime.now();
    final durationMs = now.difference(startedAt).inMilliseconds.clamp(0, 3600000);
    final recordingId = 'rec_${now.millisecondsSinceEpoch}';

    if (_controller == null || !_controller!.value.isInitialized) {
      _isRecording = false;
      _isAutoArmed = false;
      final hash = sha256
          .convert(utf8.encode('sim_video_${startedAt.toIso8601String()}'))
          .toString();
      _lastVideoSha256 = hash;
      _recordingStartedAt = null;
      await _persistClipMetadata(RecordedRaceClip(
        recordingId: recordingId,
        raceId: raceId,
        heatId: heatId,
        discipline: discipline,
        fileName: '$recordingId.mp4',
        filePath: 'simulated://$recordingId.mp4',
        recordedAt: now,
        durationMillis: durationMs,
        fileSizeBytes: 0,
        sha256Hash: hash,
        isSimulated: true,
      ));
      notifyListeners();
      return null;
    }

    try {
      final tempFile = await _controller!.stopVideoRecording();
      _isRecording = false;
      _isAutoArmed = false;
      _recordingStartedAt = null;

      XFile finalFile = tempFile;
      int sizeBytes = 0;
      String hash;
      try {
        final bytes = await tempFile.readAsBytes();
        sizeBytes = bytes.length;
        hash = sha256.convert(bytes).toString();
      } catch (_) {
        hash = sha256.convert(utf8.encode(tempFile.path)).toString();
      }

      final recDir = await _resolveRecordingsDirectory();
      final ext = p.extension(tempFile.path).isNotEmpty ? p.extension(tempFile.path) : '.mp4';
      final fileName = '${discipline.replaceAll(RegExp(r"[^a-zA-Z0-9]+"), "_")}_${now.millisecondsSinceEpoch}$ext';

      if (recDir != null) {
        final destPath = p.join(recDir.path, fileName);
        try {
          await File(tempFile.path).copy(destPath);
          finalFile = XFile(destPath);
        } catch (_) {}
      }

      _lastRecordedVideo = finalFile;
      _lastVideoSha256 = hash;

      await _persistClipMetadata(RecordedRaceClip(
        recordingId: recordingId,
        raceId: raceId,
        heatId: heatId,
        discipline: discipline,
        fileName: fileName,
        filePath: finalFile.path,
        recordedAt: now,
        durationMillis: durationMs,
        fileSizeBytes: sizeBytes,
        sha256Hash: hash,
      ));

      notifyListeners();
      return finalFile;
    } catch (e) {
      _isRecording = false;
      _recordingStartedAt = null;
      _errorMessage = 'Stop video recording error: $e';
      notifyListeners();
      return null;
    }
  }

  /// Triggered automatically when a remote T0 Start Gun impulse arrives over network.
  /// If [recordWindow] is null, recording continues until stopped manually via [stopVideoRecording].
  Future<void> triggerAutoRecordOnT0({
    Duration? recordWindow,
    String raceId = 'race_active',
    String heatId = 'heat_1',
    String discipline = 'Track Event',
    VoidCallback? onAutoStopped,
  }) async {
    if (!_isAutoArmed || _isRecording) return;
    final started = await startVideoRecording();
    if (!started) return;

    _autoStopTimer?.cancel();
    if (recordWindow != null) {
      _autoStopTimer = Timer(recordWindow, () async {
        await stopVideoRecording(
          raceId: raceId,
          heatId: heatId,
          discipline: discipline,
        );
        onAutoStopped?.call();
      });
    }
  }

  /// Captures an instantaneous snapshot for frame evidence and photo-finish inspection
  Future<XFile?> captureFrameSnapshot() async {
    if (_controller == null || !_controller!.value.isInitialized) return null;
    try {
      final file = await _controller!.takePicture();
      return file;
    } catch (e) {
      _errorMessage = 'Capture snapshot error: $e';
      notifyListeners();
      return null;
    }
  }

  @override
  void dispose() {
    _autoStopTimer?.cancel();
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }
}
