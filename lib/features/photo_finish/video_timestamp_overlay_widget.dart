import 'dart:async';
import 'package:flutter/material.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/camera_evidence/video_timestamp_config.dart';

/// Renders a non-blocking, corner-aligned live preview of the timestamp overlay
/// directly inside the camera frame before and during recording.
///
/// While recording, elapsed time is read directly from [LiveCameraService.recordingElapsedMillis]
/// (backed by a monotonic [Stopwatch]), while the actual saved MP4 burn-in uses
/// per-frame video presentation timestamps (PTS).
class VideoTimestampLiveOverlay extends StatefulWidget {
  final LiveCameraService cameraService;
  final int matchElapsedMillis;
  final int previewFrameNumber;

  const VideoTimestampLiveOverlay({
    super.key,
    required this.cameraService,
    required this.matchElapsedMillis,
    this.previewFrameNumber = 0,
  });

  @override
  State<VideoTimestampLiveOverlay> createState() =>
      _VideoTimestampLiveOverlayState();
}

class _VideoTimestampLiveOverlayState extends State<VideoTimestampLiveOverlay> {
  Timer? _previewRefreshTimer;

  @override
  void initState() {
    super.initState();
    widget.cameraService.addListener(_onServiceChanged);
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant VideoTimestampLiveOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cameraService != widget.cameraService) {
      oldWidget.cameraService.removeListener(_onServiceChanged);
      widget.cameraService.addListener(_onServiceChanged);
    }
    _syncTimer();
  }

  void _onServiceChanged() {
    _syncTimer();
    if (mounted) setState(() {});
  }

  void _syncTimer() {
    final shouldTick = widget.cameraService.timestampConfig.enabled;
    if (shouldTick && _previewRefreshTimer == null) {
      _previewRefreshTimer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) {
          if (mounted) setState(() {});
        },
      );
    } else if (!shouldTick && _previewRefreshTimer != null) {
      _previewRefreshTimer?.cancel();
      _previewRefreshTimer = null;
    }
  }

  @override
  void dispose() {
    _previewRefreshTimer?.cancel();
    widget.cameraService.removeListener(_onServiceChanged);
    super.dispose();
  }

  Alignment _alignmentFor(TimestampOverlayPosition pos) {
    switch (pos) {
      case TimestampOverlayPosition.topLeft:
        return Alignment.topLeft;
      case TimestampOverlayPosition.topRight:
        return Alignment.topRight;
      case TimestampOverlayPosition.bottomLeft:
        return Alignment.bottomLeft;
      case TimestampOverlayPosition.bottomRight:
        return Alignment.bottomRight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.cameraService.timestampConfig;
    if (!config.enabled) return const SizedBox.shrink();

    final isRecording = widget.cameraService.isRecording;
    final recElapsedMs = isRecording
        ? widget.cameraService.recordingElapsedMillis
        : 0;
    final matchMs = isRecording
        ? (widget.cameraService.matchElapsedAtStartMillis + recElapsedMs)
        : widget.matchElapsedMillis;
    final estFrame = isRecording
        ? (recElapsedMs / 33.33).round()
        : widget.previewFrameNumber;

    final lines = config.formatOverlayLines(
      wallClock: DateTime.now(),
      recordingElapsedMillis: recElapsedMs,
      matchElapsedMillis: matchMs,
      frameNumber: estFrame,
    );

    return Positioned.fill(
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Align(
            alignment: _alignmentFor(config.position),
            child: Container(
              key: const Key('video_timestamp_live_overlay'),
              constraints: const BoxConstraints(maxWidth: 360),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0F1C)
                    .withValues(alpha: config.backgroundOpacity.clamp(0.2, 0.95)),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isRecording
                      ? TrueLapColors.falseStartRed.withValues(alpha: 0.8)
                      : TrueLapColors.cyanAccent.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isRecording ? Icons.fiber_manual_record : Icons.schedule,
                        color: isRecording
                            ? TrueLapColors.falseStartRed
                            : TrueLapColors.cyanAccent,
                        size: 11,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          isRecording ? 'TrueLap • REC BURN-IN ACTIVE' : 'TrueLap • OVERLAY PREVIEW',
                          style: TextStyle(
                            color: isRecording
                                ? TrueLapColors.falseStartRed
                                : TrueLapColors.cyanAccent,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  for (final line in lines)
                    Text(
                      line,
                      style: TextStyle(
                        color: config.textColor,
                        fontSize: (config.fontSize * 0.78).clamp(9.0, 18.0),
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a configuration modal for customizing the live and burned-in video
/// timestamp overlay.
Future<void> showTimestampOverlaySettingsSheet({
  required BuildContext context,
  required LiveCameraService cameraService,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF0F172A),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      return _TimestampSettingsSheetContent(cameraService: cameraService);
    },
  );
}

class _TimestampSettingsSheetContent extends StatefulWidget {
  final LiveCameraService cameraService;
  const _TimestampSettingsSheetContent({required this.cameraService});

  @override
  State<_TimestampSettingsSheetContent> createState() =>
      _TimestampSettingsSheetContentState();
}

class _TimestampSettingsSheetContentState
    extends State<_TimestampSettingsSheetContent> {
  late TextEditingController _camLabelController;

  static const List<Color> _colorChoices = [
    Colors.white,
    TrueLapColors.cyanAccent,
    Colors.amber,
    TrueLapColors.emeraldVerified,
  ];

  @override
  void initState() {
    super.initState();
    _camLabelController = TextEditingController(
      text: widget.cameraService.timestampConfig.cameraLabel,
    );
  }

  @override
  void dispose() {
    _camLabelController.dispose();
    super.dispose();
  }

  void _update(VideoTimestampOverlayConfig next) {
    widget.cameraService.updateTimestampConfig(next);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.cameraService.timestampConfig;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Video Timestamp Burn-In Settings',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const Divider(color: TrueLapColors.cardBorder),
            SwitchListTile(
              key: const Key('switch_timestamp_overlay_enabled'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Enable Timestamp Overlay',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Burns PTS-synchronized timestamps directly into saved MP4 video',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
              ),
              value: config.enabled,
              activeThumbColor: TrueLapColors.cyanAccent,
              onChanged: (val) => _update(config.copyWith(enabled: val)),
            ),
            const SizedBox(height: 8),
            const Text(
              'Overlay Corner Position',
              style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: TimestampOverlayPosition.values.map((pos) {
                final selected = config.position == pos;
                return ChoiceChip(
                  key: Key('chip_pos_${pos.wireValue}'),
                  label: Text(pos.label),
                  selected: selected,
                  selectedColor: TrueLapColors.electricBlue,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : TrueLapColors.textMuted,
                    fontSize: 12,
                  ),
                  onSelected: (_) => _update(config.copyWith(position: pos)),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            const Text(
              'Timestamp Format',
              style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<TimestampFormatPreset>(
              key: const Key('dropdown_timestamp_format'),
              initialValue: config.formatPreset,
              dropdownColor: const Color(0xFF1E293B),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: TimestampFormatPreset.values
                  .map(
                    (preset) => DropdownMenuItem(
                      value: preset,
                      child: Text(preset.label, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  _update(config.copyWith(formatPreset: val));
                }
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text(
                  'Font Size',
                  style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Text(
                  '${config.fontSize.toInt()} px',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                Expanded(
                  child: Slider(
                    key: const Key('slider_timestamp_font_size'),
                    min: 11,
                    max: 22,
                    divisions: 11,
                    value: config.fontSize.clamp(11, 22),
                    activeColor: TrueLapColors.cyanAccent,
                    onChanged: (val) => _update(config.copyWith(fontSize: val)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Text(
                  'Text Color:',
                  style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 12),
                for (final c in _colorChoices)
                  GestureDetector(
                    onTap: () => _update(config.copyWith(textColor: c)),
                    child: Container(
                      margin: const EdgeInsets.only(right: 10),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: config.textColor == c
                              ? TrueLapColors.electricBlue
                              : Colors.white24,
                          width: config.textColor == c ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('field_camera_label'),
              controller: _camLabelController,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: const InputDecoration(
                labelText: 'Custom Camera Label',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              onChanged: (val) => _update(
                config.copyWith(
                  cameraLabel: val.trim().isEmpty ? 'Finish Line Cam A' : val.trim(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('switch_burn_finish_line'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Burn Finish Line into Video',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              subtitle: const Text(
                'Renders the aligned vertical finish line directly onto saved video frames',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
              ),
              value: config.burnFinishLine,
              activeThumbColor: TrueLapColors.falseStartRed,
              onChanged: (val) => _update(config.copyWith(burnFinishLine: val)),
            ),
            SwitchListTile(
              key: const Key('switch_preserve_original_video'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Preserve Original Unmodified Video',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              subtitle: const Text(
                'Keeps a raw copy alongside the timestamp-burned file for audit verification',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
              ),
              value: config.preserveOriginalUnmodified,
              activeThumbColor: TrueLapColors.emeraldVerified,
              onChanged: (val) =>
                  _update(config.copyWith(preserveOriginalUnmodified: val)),
            ),
          ],
        ),
      ),
    );
  }
}
