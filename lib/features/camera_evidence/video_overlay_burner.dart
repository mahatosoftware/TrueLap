import 'dart:io';
import 'package:flutter/services.dart';
import 'package:truelap/features/camera_evidence/video_timestamp_config.dart';

/// Platform-channel bridge that burns per-frame PTS-synchronized timestamp
/// overlays into recorded MP4 videos on Android (MediaCodec + OpenGL ES) and
/// iOS (AVFoundation + CoreGraphics).
class VideoOverlayBurner {
  static const MethodChannel _channel =
      MethodChannel('in.mahato.truelap/video_overlay');

  const VideoOverlayBurner();

  /// Burns the timestamp overlay into [inputPath] and writes to [outputPath].
  ///
  /// Uses each frame's actual presentation timestamp (PTS) relative to the
  /// monotonic recording start, preserving original resolution, aspect ratio,
  /// and audio track. Returns [VideoBurnResult] with `burned: false` if
  /// native processing is unavailable (e.g. headless test environments).
  Future<VideoBurnResult> burnTimestampOverlay({
    required String inputPath,
    required String outputPath,
    required VideoTimestampOverlayConfig config,
    required DateTime recordingStartWallClock,
    required int matchElapsedAtStartMillis,
  }) async {
    if (!config.enabled && !config.burnFinishLine) {
      return VideoBurnResult(burned: false, outputPath: inputPath);
    }

    if (!File(inputPath).existsSync()) {
      return VideoBurnResult(
        burned: false,
        outputPath: inputPath,
        errorMessage: 'Input video file not found: $inputPath',
      );
    }

    try {
      final result = await _channel.invokeMapMethod<dynamic, dynamic>(
        'burnTimestampOverlay',
        <String, dynamic>{
          'inputPath': inputPath,
          'outputPath': outputPath,
          'burnTimestamp': config.enabled,
          'burnFinishLine': config.burnFinishLine,
          'finishLineX': config.finishLineX,
          'position': config.position.wireValue,
          'formatPreset': config.formatPreset.wireValue,
          'fontSize': config.fontSize,
          'textColorArgb': config.textColor.toARGB32(),
          'backgroundOpacity': config.backgroundOpacity,
          'tournamentName': config.tournamentName,
          'matchId': config.matchId,
          'cameraLabel': config.cameraLabel,
          'recordingStartEpochMillis':
              recordingStartWallClock.millisecondsSinceEpoch,
          'utcOffsetMillis':
              recordingStartWallClock.timeZoneOffset.inMilliseconds,
          'matchElapsedAtStartMillis': matchElapsedAtStartMillis,
        },
      );

      if (result == null) {
        return VideoBurnResult(
          burned: false,
          outputPath: inputPath,
          errorMessage: 'Native processor returned null.',
        );
      }

      return VideoBurnResult.fromMap(result, inputPath);
    } on MissingPluginException {
      return VideoBurnResult(
        burned: false,
        outputPath: inputPath,
        errorMessage: 'Native video overlay plugin not registered on platform.',
      );
    } catch (e) {
      return VideoBurnResult(
        burned: false,
        outputPath: inputPath,
        errorMessage: 'Burn-in failed: $e',
      );
    }
  }
}
