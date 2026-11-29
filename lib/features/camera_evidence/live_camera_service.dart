import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:truelap/features/camera_evidence/video_overlay_burner.dart';
import 'package:truelap/features/camera_evidence/video_timestamp_config.dart';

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
  final String? originalUnmodifiedPath;
  final String? originalSha256Hash;
  final bool hasBurnedTimestampOverlay;
  final double? estimatedFps;
  final int? frameCount;
  final int? droppedFrames;
  final String? matchId;
  final String? tournamentName;
  final String? cameraLabel;
  final String? timingPrecisionNote;
  final Map<String, dynamic>? timestampOverlayConfig;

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
    this.originalUnmodifiedPath,
    this.originalSha256Hash,
    this.hasBurnedTimestampOverlay = false,
    this.estimatedFps,
    this.frameCount,
    this.droppedFrames,
    this.matchId,
    this.tournamentName,
    this.cameraLabel,
    this.timingPrecisionNote,
    this.timestampOverlayConfig,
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
    if (originalUnmodifiedPath != null) 'originalUnmodifiedPath': originalUnmodifiedPath,
    if (originalSha256Hash != null) 'originalSha256Hash': originalSha256Hash,
    'hasBurnedTimestampOverlay': hasBurnedTimestampOverlay,
    if (estimatedFps != null) 'estimatedFps': estimatedFps,
    if (frameCount != null) 'frameCount': frameCount,
    if (droppedFrames != null) 'droppedFrames': droppedFrames,
    if (matchId != null) 'matchId': matchId,
    if (tournamentName != null) 'tournamentName': tournamentName,
    if (cameraLabel != null) 'cameraLabel': cameraLabel,
    if (timingPrecisionNote != null) 'timingPrecisionNote': timingPrecisionNote,
    if (timestampOverlayConfig != null) 'timestampOverlayConfig': timestampOverlayConfig,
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
      originalUnmodifiedPath: json['originalUnmodifiedPath'] as String?,
      originalSha256Hash: json['originalSha256Hash'] as String?,
      hasBurnedTimestampOverlay: json['hasBurnedTimestampOverlay'] as bool? ?? false,
      estimatedFps: (json['estimatedFps'] as num?)?.toDouble(),
      frameCount: (json['frameCount'] as num?)?.toInt(),
      droppedFrames: (json['droppedFrames'] as num?)?.toInt(),
      matchId: json['matchId'] as String?,
      tournamentName: json['tournamentName'] as String?,
      cameraLabel: json['cameraLabel'] as String?,
      timingPrecisionNote: json['timingPrecisionNote'] as String?,
      timestampOverlayConfig: json['timestampOverlayConfig'] as Map<String, dynamic>?,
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
  bool _isDisposed = false;
  String? _errorMessage;
  int _selectedCameraIndex = 0;
  bool _isTorchOn = false;
  bool _isExposureLocked = false;
  bool _isFocusLocked = false;
  bool _isRecording = false;
  bool _isAutoArmed = false;
  DateTime? _recordingStartedAt;
  final Stopwatch _recordingStopwatch = Stopwatch();
  int _matchElapsedAtStartMillis = 0;
  bool _isProcessingOverlay = false;
  VideoTimestampOverlayConfig _timestampConfig = const VideoTimestampOverlayConfig();
  final VideoOverlayBurner _overlayBurner;
  RecordedRaceClip? _lastRecordedClip;
  XFile? _lastRecordedVideo;
  String? _lastVideoSha256;
  XFile? _lastCapturedPhoto;
  double _minZoomLevel = 1.0;
  double _maxZoomLevel = 1.0;
  double _currentZoomLevel = 1.0;
  List<double> _availableZoomLevels = const [1.0];
  Timer? _autoStopTimer;
  final Directory? storageDirectoryOverride;
  static final List<RecordedRaceClip> _inMemoryFallbackClips = [];

  LiveCameraService({
    this.storageDirectoryOverride,
    VideoOverlayBurner? overlayBurner,
  }) : _overlayBurner = overlayBurner ?? const VideoOverlayBurner();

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
  bool get isProcessingOverlay => _isProcessingOverlay;
  DateTime? get recordingStartedAt => _recordingStartedAt;
  int get recordingElapsedMillis => _recordingStopwatch.elapsedMilliseconds;
  int get matchElapsedAtStartMillis => _matchElapsedAtStartMillis;
  VideoTimestampOverlayConfig get timestampConfig => _timestampConfig;
  RecordedRaceClip? get lastRecordedClip => _lastRecordedClip;
  XFile? get lastRecordedVideo => _lastRecordedVideo;
  String? get lastVideoSha256 => _lastVideoSha256;
  XFile? get lastCapturedPhoto => _lastCapturedPhoto;

  void updateTimestampConfig(VideoTimestampOverlayConfig config) {
    _timestampConfig = config;
    notifyListeners();
  }
  double get minZoomLevel => _minZoomLevel;
  double get maxZoomLevel => _maxZoomLevel;
  double get currentZoomLevel => _currentZoomLevel;
  List<double> get availableZoomLevels => List.unmodifiable(_availableZoomLevels);
  bool get hasUltraWide =>
      _availableZoomLevels.any((z) => z < 1.0) ||
      _availableCameras.any((c) => c.lensType == CameraLensType.ultraWide);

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
    if (_isInitializing || _isDisposed) return false;
    _isInitializing = true;
    _errorMessage = null;
    if (!_isDisposed) notifyListeners();

    try {
      _availableCameras = await availableCameras();
      if (_isDisposed) return false;
      if (_availableCameras.isEmpty) {
        _errorMessage = 'No physical camera detected on this device.';
        _isInitialized = false;
        _isInitializing = false;
        if (!_isDisposed) notifyListeners();
        return false;
      }

      // Prioritize rear/back camera (typically mounted in-line with finish plane).
      // Prefer an ultra-wide physical back lens if explicitly reported by hardware.
      int targetIndex = _availableCameras.indexWhere(
        (cam) => cam.lensDirection == CameraLensDirection.back && cam.lensType == CameraLensType.ultraWide,
      );
      if (targetIndex < 0) {
        targetIndex = _availableCameras.indexWhere(
          (cam) => cam.lensDirection == CameraLensDirection.back,
        );
      }
      if (targetIndex < 0) targetIndex = 0;
      _selectedCameraIndex = targetIndex;

      await _setupController(_availableCameras[_selectedCameraIndex], preset);
      if (_isDisposed) return false;
      _isInitialized = true;
      _isInitializing = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = 'Camera initialization failed: $e';
      _isInitialized = false;
      _isInitializing = false;
      if (!_isDisposed) notifyListeners();
      return false;
    }
  }

  Future<void> _setupController(CameraDescription camera, ResolutionPreset preset) async {
    if (_controller != null) {
      final old = _controller;
      _controller = null;
      _isInitialized = false;
      try {
        await old!.dispose();
      } catch (_) {}
    }

    // Try requested preset, falling back to medium/low if the sensor/device rejects high
    final presetsToTry = <ResolutionPreset>[
      preset,
      if (preset != ResolutionPreset.medium) ResolutionPreset.medium,
      if (preset != ResolutionPreset.low) ResolutionPreset.low,
    ];

    CameraController? newController;
    Object? lastError;
    for (final p in presetsToTry) {
      final candidate = CameraController(camera, p, enableAudio: false);
      try {
        await candidate.initialize();
        newController = candidate;
        break;
      } catch (e) {
        lastError = e;
        try {
          await candidate.dispose();
        } catch (_) {}
      }
    }

    if (newController == null) {
      throw lastError ?? StateError('Unable to initialize CameraController');
    }

    // Guard against widget disposal while async initialize() was awaiting
    if (_isDisposed) {
      try {
        await newController.dispose();
      } catch (_) {}
      return;
    }
    try {
      await newController.prepareForVideoRecording();
    } catch (_) {
      // Optional optimization; some platforms/simulators don't implement prepareForVideoRecording
    }

    // Discover optical and digital zoom range (ultra-wide < 1.0x, wide 1.0x, telephoto >= 2.0x)
    try {
      _minZoomLevel = await newController.getMinZoomLevel();
      _maxZoomLevel = await newController.getMaxZoomLevel();
    } catch (_) {
      _minZoomLevel = 1.0;
      _maxZoomLevel = 1.0;
    }

    final options = <double>[];
    // If hardware supports ultra-wide FOV (< 1.0x)
    if (_minZoomLevel <= 0.65) {
      options.add(_minZoomLevel <= 0.55 ? 0.5 : double.parse(_minZoomLevel.toStringAsFixed(1)));
    }
    // Standard 1x lens
    if (_minZoomLevel <= 1.0 && _maxZoomLevel >= 1.0) {
      options.add(1.0);
    }
    // Telephoto 2x lens
    if (_maxZoomLevel >= 2.0) {
      options.add(2.0);
    }
    if (options.isEmpty) {
      options.add(1.0);
    }
    _availableZoomLevels = options;

    // Default to the widest suitable field of view to maximize finish-line coverage
    _currentZoomLevel = _availableZoomLevels.first;
    try {
      await newController.setZoomLevel(_currentZoomLevel);
    } catch (_) {}

    _controller = newController;
  }

  /// Sets the active optical / digital zoom level without stretching or distorting.
  Future<void> setZoomLevel(double zoom) async {
    final clamped = zoom.clamp(_minZoomLevel, _maxZoomLevel);
    if (_controller == null || !_controller!.value.isInitialized) {
      _currentZoomLevel = clamped;
      notifyListeners();
      return;
    }
    try {
      await _controller!.setZoomLevel(clamped);
      _currentZoomLevel = clamped;
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Set zoom error: $e';
      notifyListeners();
    }
  }

  /// Switches to the next available camera sensor (e.g., Back -> Front -> External)
  Future<void> switchCamera({ResolutionPreset preset = ResolutionPreset.high}) async {
    if (_isDisposed || _isInitializing || _isRecording || _availableCameras.length <= 1) {
      return;
    }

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

  /// Starts local high-speed video recording for finish line adjudication.
  /// Uses a monotonic [Stopwatch] for elapsed time accuracy.
  Future<bool> startVideoRecording({int matchElapsedMillis = 0}) async {
    if (_isRecording) return true;
    _matchElapsedAtStartMillis = matchElapsedMillis < 0 ? 0 : matchElapsedMillis;
    if (_controller == null || !_controller!.value.isInitialized) {
      // Allow simulated recording state tracking when hardware camera is unavailable
      _isRecording = true;
      _recordingStartedAt = DateTime.now();
      _recordingStopwatch
        ..reset()
        ..start();
      notifyListeners();
      return true;
    }
    try {
      await _controller!.startVideoRecording();
      _isRecording = true;
      _recordingStartedAt = DateTime.now();
      _recordingStopwatch
        ..reset()
        ..start();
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

  /// Stops local high-speed video recording, burns PTS-synchronized timestamp
  /// overlay (when enabled), preserves optional unmodified original, and computes
  /// SHA-256 tamper evidence hashes.
  Future<XFile?> stopVideoRecording({
    String raceId = 'race_active',
    String heatId = 'heat_1',
    String discipline = 'Track Event',
  }) async {
    _autoStopTimer?.cancel();
    _autoStopTimer = null;

    if (!_isRecording) return null;

    _recordingStopwatch.stop();
    final startedAt = _recordingStartedAt ?? DateTime.now();
    final now = DateTime.now();
    // Use monotonic Stopwatch elapsed time instead of wall-clock diff
    final durationMs = _recordingStopwatch.elapsedMilliseconds.clamp(0, 3600000);
    final recordingId = 'rec_${now.millisecondsSinceEpoch}';

    if (_controller == null || !_controller!.value.isInitialized) {
      _isRecording = false;
      _isAutoArmed = false;
      final hash = sha256
          .convert(utf8.encode('sim_video_${startedAt.toIso8601String()}'))
          .toString();
      _lastVideoSha256 = hash;
      _recordingStartedAt = null;
      final clip = RecordedRaceClip(
        recordingId: recordingId,
        raceId: raceId,
        heatId: heatId,
        discipline: discipline,
        fileName: '$recordingId.mp4',
        filePath: 'simulated://$recordingId.mp4',
        recordedAt: startedAt,
        durationMillis: durationMs,
        fileSizeBytes: 0,
        sha256Hash: hash,
        isSimulated: true,
        hasBurnedTimestampOverlay: _timestampConfig.enabled || _timestampConfig.burnFinishLine,
        matchId: _timestampConfig.matchId,
        tournamentName: _timestampConfig.tournamentName,
        cameraLabel: _timestampConfig.cameraLabel,
        timingPrecisionNote:
            'Monotonic clock elapsed time; simulated stream without hardware PTS.',
        timestampOverlayConfig: _timestampConfig.toJson(),
      );
      _lastRecordedClip = clip;
      await _persistClipMetadata(clip);
      notifyListeners();
      return null;
    }

    try {
      final tempFile = await _controller!.stopVideoRecording();
      _isRecording = false;
      _isAutoArmed = false;
      _recordingStartedAt = null;

      XFile finalFile = tempFile;
      String? originalPath;
      String? originalHash;
      bool hasBurned = false;
      double? estimatedFps;
      int? frameCount;
      int? droppedFrames;
      int finalDurationMs = durationMs;

      int sizeBytes = 0;
      String hash;
      try {
        final origBytes = await tempFile.readAsBytes();
        sizeBytes = origBytes.length;
        originalHash = sha256.convert(origBytes).toString();
        hash = originalHash;
      } catch (_) {
        hash = sha256.convert(utf8.encode(tempFile.path)).toString();
      }

      final recDir = await _resolveRecordingsDirectory();
      final ext = p.extension(tempFile.path).isNotEmpty ? p.extension(tempFile.path) : '.mp4';
      final safeDisp = discipline.replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
      final fileName = '${safeDisp}_${now.millisecondsSinceEpoch}$ext';

      if (recDir != null) {
        final destPath = p.join(recDir.path, fileName);
        final origDestPath = p.join(
          recDir.path,
          '${safeDisp}_${now.millisecondsSinceEpoch}_original$ext',
        );

        try {
          if (_timestampConfig.enabled || _timestampConfig.burnFinishLine) {
            // Preserve raw unmodified video first when requested
            final inputForBurn = _timestampConfig.preserveOriginalUnmodified
                ? origDestPath
                : tempFile.path;
            await File(tempFile.path).copy(inputForBurn);
            if (_timestampConfig.preserveOriginalUnmodified) {
              originalPath = origDestPath;
            }

            _isProcessingOverlay = true;
            notifyListeners();

            final burnResult = await _overlayBurner.burnTimestampOverlay(
              inputPath: inputForBurn,
              outputPath: destPath,
              config: _timestampConfig,
              recordingStartWallClock: startedAt,
              matchElapsedAtStartMillis: _matchElapsedAtStartMillis,
            );

            _isProcessingOverlay = false;

            if (burnResult.burned && File(burnResult.outputPath).existsSync()) {
              hasBurned = true;
              finalFile = XFile(burnResult.outputPath);
              estimatedFps = burnResult.estimatedFps;
              frameCount = burnResult.frameCount;
              droppedFrames = burnResult.droppedFrames;
              if (burnResult.durationMillis > 0) {
                finalDurationMs = burnResult.durationMillis;
              }
              final burnedBytes = await File(burnResult.outputPath).readAsBytes();
              sizeBytes = burnedBytes.length;
              hash = sha256.convert(burnedBytes).toString();
            } else {
              // Fallback to raw recording if native burn-in is unavailable
              if (!File(destPath).existsSync()) {
                await File(inputForBurn).copy(destPath);
              }
              finalFile = XFile(destPath);
            }
          } else {
            await File(tempFile.path).copy(destPath);
            finalFile = XFile(destPath);
          }
        } catch (_) {
          _isProcessingOverlay = false;
        }
      }

      _lastRecordedVideo = finalFile;
      _lastVideoSha256 = hash;

      final fpsForNote = (estimatedFps != null && estimatedFps > 0) ? estimatedFps : 30.0;
      final precisionNote = hasBurned
          ? 'Timestamps burned per frame using video presentation timestamps (PTS) and monotonic clock. Effective temporal resolution ~${(1000.0 / fpsForNote).toStringAsFixed(1)} ms/frame at ${fpsForNote.toStringAsFixed(1)} fps.'
          : 'Elapsed time recorded via monotonic clock. Raw video stream preserved without overlay burn-in.';

      final clip = RecordedRaceClip(
        recordingId: recordingId,
        raceId: raceId,
        heatId: heatId,
        discipline: discipline,
        fileName: fileName,
        filePath: finalFile.path,
        recordedAt: startedAt,
        durationMillis: finalDurationMs,
        fileSizeBytes: sizeBytes,
        sha256Hash: hash,
        originalUnmodifiedPath: originalPath,
        originalSha256Hash: originalHash,
        hasBurnedTimestampOverlay: hasBurned,
        estimatedFps: estimatedFps,
        frameCount: frameCount,
        droppedFrames: droppedFrames,
        matchId: _timestampConfig.matchId,
        tournamentName: _timestampConfig.tournamentName,
        cameraLabel: _timestampConfig.cameraLabel,
        timingPrecisionNote: precisionNote,
        timestampOverlayConfig: _timestampConfig.toJson(),
      );
      _lastRecordedClip = clip;
      await _persistClipMetadata(clip);

      notifyListeners();
      return finalFile;
    } catch (e) {
      _isRecording = false;
      _isProcessingOverlay = false;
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
      _lastCapturedPhoto = file;
      notifyListeners();
      return file;
    } catch (e) {
      _errorMessage = 'Capture snapshot error: $e';
      notifyListeners();
      return null;
    }
  }

  /// Captures a full-resolution native photo with optional device orientation locking.
  /// Does not perform any automatic cropping, preserving the full finish line area.
  Future<XFile?> takePhoto({DeviceOrientation? orientation}) async {
    if (_controller == null || !_controller!.value.isInitialized) return null;
    try {
      if (orientation != null) {
        try {
          await _controller!.lockCaptureOrientation(orientation);
        } catch (_) {}
      }
      final file = await _controller!.takePicture();
      if (orientation != null) {
        try {
          await _controller!.unlockCaptureOrientation();
        } catch (_) {}
      }
      _lastCapturedPhoto = file;
      notifyListeners();
      return file;
    } catch (e) {
      _errorMessage = 'Photo capture error: $e';
      notifyListeners();
      return null;
    }
  }

  /// Clears the last captured photo (e.g. for retakes).
  void clearLastCapturedPhoto() {
    _lastCapturedPhoto = null;
    notifyListeners();
  }

  /// Calculates the sensor preview aspect ratio without stretching or distortion.
  /// In landscape: width / height (typically ~16:9 or ~4:3).
  /// In portrait: height / width (typically ~9:16 or ~3:4).
  double getPreviewAspectRatio({bool isLandscape = false}) {
    if (_controller != null && _controller!.value.isInitialized) {
      final previewSize = _controller!.value.previewSize;
      if (previewSize != null && previewSize.height > 0 && previewSize.width > 0) {
        return isLandscape
            ? (previewSize.width / previewSize.height)
            : (previewSize.height / previewSize.width);
      }
    }
    return isLandscape ? (16.0 / 9.0) : (9.0 / 16.0);
  }

  /// Suspends camera preview on app pause to conserve resources and avoid memory leaks.
  Future<void> pauseCamera() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      await _controller!.pausePreview();
    } catch (_) {}
  }

  /// Resumes camera preview on app resume.
  Future<void> resumeCamera() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      await _controller!.resumePreview();
    } catch (_) {}
  }

  @visibleForTesting
  void configureZoomForTesting({
    required double minZoom,
    required double maxZoom,
    required List<double> availableZoomLevels,
    double? currentZoom,
  }) {
    _minZoomLevel = minZoom;
    _maxZoomLevel = maxZoom;
    _availableZoomLevels = availableZoomLevels;
    _currentZoomLevel = currentZoom ?? availableZoomLevels.first;
    notifyListeners();
  }

  @visibleForTesting
  void setLastCapturedPhotoForTesting(XFile? photo) {
    _lastCapturedPhoto = photo;
    notifyListeners();
  }

  /// Safely handles app lifecycle transitions so OS camera locks don't cause
  /// `CameraAccessException` / `CAMERA_IN_USE` when returning from background.
  Future<void> handleAppLifecycleChange(AppLifecycleState state) async {
    if (_isDisposed) return;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (!_isRecording && _controller != null) {
        final old = _controller;
        _controller = null;
        _isInitialized = false;
        if (!_isDisposed) notifyListeners();
        try {
          await old?.dispose();
        } catch (_) {}
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && !_isInitializing && _availableCameras.isNotEmpty) {
        await initialize();
      }
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _autoStopTimer?.cancel();
    _controller?.dispose();
    _controller = null;
    super.dispose();
  }
}
