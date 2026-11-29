import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Corner placement for the burned-in and preview timestamp overlay.
enum TimestampOverlayPosition {
  topLeft('Top Left'),
  topRight('Top Right'),
  bottomLeft('Bottom Left'),
  bottomRight('Bottom Right');

  final String label;
  const TimestampOverlayPosition(this.label);

  String get wireValue => name;

  static TimestampOverlayPosition fromWire(String? value) {
    return TimestampOverlayPosition.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TimestampOverlayPosition.topLeft,
    );
  }
}

/// Format presets controlling which fields appear in the timestamp HUD.
enum TimestampFormatPreset {
  fullWithMillis('Full (Date + Elapsed + Match + Frame)'),
  compactElapsed('Elapsed Only (HH:MM:SS.mmm)'),
  wallClockAndFrame('Wall Clock + Frame Counter'),
  matchAndTournament('Tournament + Match + Elapsed');

  final String label;
  const TimestampFormatPreset(this.label);

  String get wireValue => name;

  static TimestampFormatPreset fromWire(String? value) {
    return TimestampFormatPreset.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TimestampFormatPreset.fullWithMillis,
    );
  }
}

/// Configuration for the live and burned-in video timestamp overlay.
class VideoTimestampOverlayConfig {
  final bool enabled;
  final TimestampOverlayPosition position;
  final TimestampFormatPreset formatPreset;
  final double fontSize;
  final Color textColor;
  final double backgroundOpacity;
  final String tournamentName;
  final String matchId;
  final String cameraLabel;
  final bool preserveOriginalUnmodified;
  final bool burnFinishLine;
  final double finishLineX;

  const VideoTimestampOverlayConfig({
    this.enabled = true,
    this.position = TimestampOverlayPosition.topLeft,
    this.formatPreset = TimestampFormatPreset.fullWithMillis,
    this.fontSize = 14.0,
    this.textColor = Colors.white,
    this.backgroundOpacity = 0.72,
    this.tournamentName = 'SportsTurf Meet',
    this.matchId = 'MATCH-01',
    this.cameraLabel = 'Finish Line Cam A',
    this.preserveOriginalUnmodified = true,
    this.burnFinishLine = true,
    this.finishLineX = 0.52,
  });

  VideoTimestampOverlayConfig copyWith({
    bool? enabled,
    TimestampOverlayPosition? position,
    TimestampFormatPreset? formatPreset,
    double? fontSize,
    Color? textColor,
    double? backgroundOpacity,
    String? tournamentName,
    String? matchId,
    String? cameraLabel,
    bool? preserveOriginalUnmodified,
    bool? burnFinishLine,
    double? finishLineX,
  }) {
    return VideoTimestampOverlayConfig(
      enabled: enabled ?? this.enabled,
      position: position ?? this.position,
      formatPreset: formatPreset ?? this.formatPreset,
      fontSize: fontSize ?? this.fontSize,
      textColor: textColor ?? this.textColor,
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      tournamentName: tournamentName ?? this.tournamentName,
      matchId: matchId ?? this.matchId,
      cameraLabel: cameraLabel ?? this.cameraLabel,
      preserveOriginalUnmodified:
          preserveOriginalUnmodified ?? this.preserveOriginalUnmodified,
      burnFinishLine: burnFinishLine ?? this.burnFinishLine,
      finishLineX: (finishLineX ?? this.finishLineX).clamp(0.05, 0.95),
    );
  }

  /// Formats `HH:MM:SS.mmm` from a millisecond duration.
  static String formatDurationMillis(int millis) {
    final safeMs = millis < 0 ? 0 : millis;
    final hours = (safeMs ~/ 3600000).toString().padLeft(2, '0');
    final minutes = ((safeMs % 3600000) ~/ 60000).toString().padLeft(2, '0');
    final seconds = ((safeMs % 60000) ~/ 1000).toString().padLeft(2, '0');
    final ms = (safeMs % 1000).toString().padLeft(3, '0');
    return '$hours:$minutes:$seconds.$ms';
  }

  /// Formats `MM:SS` for compact live recording badge.
  static String formatShortDuration(int millis) {
    final safeMs = millis < 0 ? 0 : millis;
    final minutes = (safeMs ~/ 60000).toString().padLeft(2, '0');
    final seconds = ((safeMs % 60000) ~/ 1000).toString().padLeft(2, '0');
    final tenths = ((safeMs % 1000) ~/ 100).toString();
    return '$minutes:$seconds.$tenths';
  }

  /// Builds the exact multi-line overlay strings for preview and verification.
  List<String> formatOverlayLines({
    required DateTime wallClock,
    required int recordingElapsedMillis,
    required int matchElapsedMillis,
    required int frameNumber,
  }) {
    final dateTimeStr = DateFormat('yyyy-MM-dd HH:mm:ss.SSS').format(wallClock);
    final recStr = formatDurationMillis(recordingElapsedMillis);
    final matchStr = formatDurationMillis(matchElapsedMillis);
    final frameStr = 'F#${frameNumber.toString().padLeft(5, '0')}';

    switch (formatPreset) {
      case TimestampFormatPreset.fullWithMillis:
        return [
          'TrueLap | $tournamentName | $matchId | $cameraLabel',
          dateTimeStr,
          'REC $recStr | MATCH $matchStr | $frameStr',
        ];
      case TimestampFormatPreset.compactElapsed:
        return [
          'TrueLap | $cameraLabel | $matchId',
          'REC $recStr | $frameStr',
        ];
      case TimestampFormatPreset.wallClockAndFrame:
        return [
          'TrueLap | $cameraLabel',
          '$dateTimeStr | $frameStr',
        ];
      case TimestampFormatPreset.matchAndTournament:
        return [
          'TrueLap | $tournamentName | $matchId',
          'MATCH $matchStr | REC $recStr | $frameStr',
        ];
    }
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'position': position.wireValue,
        'formatPreset': formatPreset.wireValue,
        'fontSize': fontSize,
        'textColorArgb': textColor.toARGB32(),
        'backgroundOpacity': backgroundOpacity,
        'tournamentName': tournamentName,
        'matchId': matchId,
        'cameraLabel': cameraLabel,
        'preserveOriginalUnmodified': preserveOriginalUnmodified,
        'burnFinishLine': burnFinishLine,
        'finishLineX': finishLineX,
      };

  factory VideoTimestampOverlayConfig.fromJson(Map<String, dynamic> json) {
    return VideoTimestampOverlayConfig(
      enabled: json['enabled'] as bool? ?? true,
      position: TimestampOverlayPosition.fromWire(json['position'] as String?),
      formatPreset:
          TimestampFormatPreset.fromWire(json['formatPreset'] as String?),
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 14.0,
      textColor: Color((json['textColorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF),
      backgroundOpacity:
          (json['backgroundOpacity'] as num?)?.toDouble() ?? 0.72,
      tournamentName: json['tournamentName'] as String? ?? 'SportsTurf Meet',
      matchId: json['matchId'] as String? ?? 'MATCH-01',
      cameraLabel: json['cameraLabel'] as String? ?? 'Finish Line Cam A',
      preserveOriginalUnmodified:
          json['preserveOriginalUnmodified'] as bool? ?? true,
      burnFinishLine: json['burnFinishLine'] as bool? ?? true,
      finishLineX: (json['finishLineX'] as num?)?.toDouble() ?? 0.52,
    );
  }
}

/// Result returned by the native video timestamp burn-in processor.
class VideoBurnResult {
  final bool burned;
  final String outputPath;
  final int frameCount;
  final int droppedFrames;
  final double estimatedFps;
  final int width;
  final int height;
  final int durationMillis;
  final String? errorMessage;

  const VideoBurnResult({
    required this.burned,
    required this.outputPath,
    this.frameCount = 0,
    this.droppedFrames = 0,
    this.estimatedFps = 0.0,
    this.width = 0,
    this.height = 0,
    this.durationMillis = 0,
    this.errorMessage,
  });

  factory VideoBurnResult.fromMap(
    Map<dynamic, dynamic> map,
    String fallbackPath,
  ) {
    return VideoBurnResult(
      burned: map['burned'] as bool? ?? false,
      outputPath: map['outputPath'] as String? ?? fallbackPath,
      frameCount: (map['frameCount'] as num?)?.toInt() ?? 0,
      droppedFrames: (map['droppedFrames'] as num?)?.toInt() ?? 0,
      estimatedFps: (map['estimatedFps'] as num?)?.toDouble() ?? 0.0,
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      durationMillis: (map['durationMillis'] as num?)?.toInt() ?? 0,
      errorMessage: map['errorMessage'] as String?,
    );
  }
}
