import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

enum CameraPerspective {
  finishLineSide, // Primary line-scan / in-line photo finish view
  finishLineFrontal, // Head-on view for clear bib number recognition
  startLineAngle, // Starter perspective for false-start detection
}

enum VideoRecordingState {
  idle,
  bufferingPreRace, // Continuous ring buffer before race starts
  recordingRace, // Active recording after T0 start signal
  recordingPostFinish, // Continuing recording after finish crossing
  stopped,
  processingHash,
}

class CameraHardwareProfile {
  final String cameraId;
  final String modelName;
  final String lensFacing;
  final List<String> supportedResolutions;
  final List<int> supportedFrameRates; // e.g., [60, 120, 240]
  final bool supportsExposureLock;
  final bool supportsFocusLock;

  const CameraHardwareProfile({
    required this.cameraId,
    required this.modelName,
    this.lensFacing = 'rear',
    required this.supportedResolutions,
    required this.supportedFrameRates,
    this.supportsExposureLock = true,
    this.supportsFocusLock = true,
  });

  int get maxFps => supportedFrameRates.isEmpty
      ? 30
      : supportedFrameRates.reduce((a, b) => a > b ? a : b);

  bool isFpsSupported(int targetFps) => supportedFrameRates.contains(targetFps);
}

class RaceVideoRecordingSession {
  final String recordingId;
  final String raceId;
  final String heatId;
  final String cameraId;
  final CameraPerspective perspective;
  final int configuredFps;
  final String resolution;
  final int recordingStartMicros;
  final int? t0StartEventMicros;
  final int? finishEventMicros;
  final int? recordingStopMicros;
  final String? sha256Hash;
  final String localFilePath;
  final VideoRecordingState state;
  final bool storeLocallyOnly;

  const RaceVideoRecordingSession({
    required this.recordingId,
    required this.raceId,
    required this.heatId,
    required this.cameraId,
    required this.perspective,
    required this.configuredFps,
    required this.resolution,
    required this.recordingStartMicros,
    this.t0StartEventMicros,
    this.finishEventMicros,
    this.recordingStopMicros,
    this.sha256Hash,
    required this.localFilePath,
    this.state = VideoRecordingState.idle,
    this.storeLocallyOnly = true,
  });

  RaceVideoRecordingSession copyWith({
    int? t0StartEventMicros,
    int? finishEventMicros,
    int? recordingStopMicros,
    String? sha256Hash,
    VideoRecordingState? state,
    bool? storeLocallyOnly,
  }) {
    return RaceVideoRecordingSession(
      recordingId: recordingId,
      raceId: raceId,
      heatId: heatId,
      cameraId: cameraId,
      perspective: perspective,
      configuredFps: configuredFps,
      resolution: resolution,
      recordingStartMicros: recordingStartMicros,
      t0StartEventMicros: t0StartEventMicros ?? this.t0StartEventMicros,
      finishEventMicros: finishEventMicros ?? this.finishEventMicros,
      recordingStopMicros: recordingStopMicros ?? this.recordingStopMicros,
      sha256Hash: sha256Hash ?? this.sha256Hash,
      localFilePath: localFilePath,
      state: state ?? this.state,
      storeLocallyOnly: storeLocallyOnly ?? this.storeLocallyOnly,
    );
  }

  int get totalRecordedMicros {
    final stop = recordingStopMicros ?? DateTime.now().microsecondsSinceEpoch;
    return stop - recordingStartMicros;
  }

  int get totalFramesEstimate => (totalRecordedMicros * configuredFps) ~/ 1000000;
}

class StorageValidationResult {
  final int freeSpaceBytes;
  final int estimatedAvailableMinutes;
  final bool isStorageAdequate;
  final String? warningMessage;

  const StorageValidationResult({
    required this.freeSpaceBytes,
    required this.estimatedAvailableMinutes,
    required this.isStorageAdequate,
    this.warningMessage,
  });
}

class CameraRecordingService {
  final CameraHardwareProfile hardwareProfile;
  RaceVideoRecordingSession? _activeSession;

  CameraRecordingService({required this.hardwareProfile});

  RaceVideoRecordingSession? get activeSession => _activeSession;

  /// Validates storage adequacy. 1080p @ 120fps requires ~250MB per minute of high-speed recording.
  StorageValidationResult validateStorage({
    required int freeSpaceBytes,
    int targetFps = 120,
    String resolution = '1080p',
  }) {
    // Approx bitrate: 1080p@60fps ~ 150MB/min, 1080p@120fps ~ 250MB/min, 1080p@240fps ~ 500MB/min
    final bytesPerMinute = targetFps >= 240
        ? 500 * 1024 * 1024
        : targetFps >= 120
            ? 250 * 1024 * 1024
            : 150 * 1024 * 1024;

    final availableMinutes = freeSpaceBytes ~/ bytesPerMinute;
    final minRequiredSpaceBytes = 2 * 1024 * 1024 * 1024; // 2 GB minimum reserve

    final isAdequate = freeSpaceBytes >= minRequiredSpaceBytes;
    String? warning;
    if (!isAdequate) {
      warning = 'Low storage capacity! Free space (${(freeSpaceBytes / (1024 * 1024)).toStringAsFixed(0)} MB) is below safe threshold of 2 GB.';
    }

    return StorageValidationResult(
      freeSpaceBytes: freeSpaceBytes,
      estimatedAvailableMinutes: availableMinutes,
      isStorageAdequate: isAdequate,
      warningMessage: warning,
    );
  }

  /// Begins video recording with verified frame rate and resolution.
  /// Videos are stored locally on-device by default to avoid large cloud video uploads.
  RaceVideoRecordingSession startRecording({
    required String raceId,
    required String heatId,
    required CameraPerspective perspective,
    int requestedFps = 120,
    String resolution = '1080p',
    bool storeLocallyOnly = true,
  }) {
    // Enforce truth in camera specs: never advertise or set unsupported FPS
    final validatedFps = hardwareProfile.isFpsSupported(requestedFps)
        ? requestedFps
        : hardwareProfile.maxFps;

    final session = RaceVideoRecordingSession(
      recordingId: const Uuid().v4(),
      raceId: raceId,
      heatId: heatId,
      cameraId: hardwareProfile.cameraId,
      perspective: perspective,
      configuredFps: validatedFps,
      resolution: resolution,
      recordingStartMicros: DateTime.now().microsecondsSinceEpoch,
      localFilePath: '/storage/truelap/evidence_${raceId}_${heatId}_${hardwareProfile.cameraId}.mp4',
      state: VideoRecordingState.bufferingPreRace,
      storeLocallyOnly: storeLocallyOnly,
    );

    _activeSession = session;
    return session;
  }

  /// Locks start gun event marker (T0)
  void markStartEvent(int t0MonotonicMicros) {
    if (_activeSession == null) return;
    _activeSession = _activeSession!.copyWith(
      t0StartEventMicros: t0MonotonicMicros,
      state: VideoRecordingState.recordingRace,
    );
  }

  /// Marks finish line crossing moment
  void markFinishEvent(int finishMonotonicMicros) {
    if (_activeSession == null) return;
    _activeSession = _activeSession!.copyWith(
      finishEventMicros: finishMonotonicMicros,
      state: VideoRecordingState.recordingPostFinish,
    );
  }

  /// Finalizes recording and computes SHA-256 cryptographic evidence hash
  RaceVideoRecordingSession stopRecording() {
    if (_activeSession == null) {
      throw StateError('No active recording session to stop');
    }

    final stopTime = DateTime.now().microsecondsSinceEpoch;
    final metadataString = '${_activeSession!.recordingId}|${_activeSession!.raceId}|'
        '${_activeSession!.recordingStartMicros}|$stopTime|${_activeSession!.configuredFps}';
    final computedHash = sha256.convert(utf8.encode(metadataString)).toString();

    _activeSession = _activeSession!.copyWith(
      recordingStopMicros: stopTime,
      sha256Hash: computedHash,
      state: VideoRecordingState.stopped,
    );

    return _activeSession!;
  }
}

class UploadProgress {
  final int totalBytes;
  final int uploadedBytes;
  final double progressFraction;
  final bool isComplete;
  final bool isPaused;

  const UploadProgress({
    required this.totalBytes,
    required this.uploadedBytes,
    required this.progressFraction,
    this.isComplete = false,
    this.isPaused = false,
  });
}

class ResumableEvidenceUploader {
  final int chunkSize; // e.g. 2 MB
  int _uploadedBytes = 0;
  bool _isPaused = false;

  ResumableEvidenceUploader({this.chunkSize = 2 * 1024 * 1024});

  int get uploadedBytes => _uploadedBytes;
  bool get isPaused => _isPaused;

  void pause() {
    _isPaused = true;
  }

  void resume() {
    _isPaused = false;
  }

  /// Uploads simulated binary chunks with resume support
  Stream<UploadProgress> uploadEvidenceStream({
    required int totalBytes,
    int initialOffset = 0,
  }) async* {
    _uploadedBytes = initialOffset;
    _isPaused = false;

    while (_uploadedBytes < totalBytes) {
      if (_isPaused) {
        yield UploadProgress(
          totalBytes: totalBytes,
          uploadedBytes: _uploadedBytes,
          progressFraction: _uploadedBytes / totalBytes,
          isPaused: true,
        );
        await Future.delayed(const Duration(milliseconds: 100));
        continue;
      }

      // Simulate chunk transfer
      await Future.delayed(const Duration(milliseconds: 10));
      _uploadedBytes = (_uploadedBytes + chunkSize).clamp(0, totalBytes);

      yield UploadProgress(
        totalBytes: totalBytes,
        uploadedBytes: _uploadedBytes,
        progressFraction: _uploadedBytes / totalBytes,
        isComplete: _uploadedBytes >= totalBytes,
        isPaused: false,
      );
    }
  }
}
