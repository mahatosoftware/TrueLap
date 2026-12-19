import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:video_player/video_player.dart';

class RecordingsBrowserScreen extends StatefulWidget {
  final LiveCameraService? liveCameraService;
  final Function(RecordedRaceClip clip)? onOpenInPhotoFinish;

  const RecordingsBrowserScreen({
    super.key,
    this.liveCameraService,
    this.onOpenInPhotoFinish,
  });

  @override
  State<RecordingsBrowserScreen> createState() => _RecordingsBrowserScreenState();
}

class _RecordingsBrowserScreenState extends State<RecordingsBrowserScreen> {
  late final LiveCameraService _cameraService;
  List<RecordedRaceClip> _clips = [];
  bool _isLoading = true;
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _cameraService = widget.liveCameraService ?? LiveCameraService();
    _loadClips();
  }

  Future<void> _loadClips() async {
    setState(() => _isLoading = true);
    final clips = await _cameraService.listSavedRecordings();
    if (mounted) {
      final validIds = clips.map((c) => c.recordingId).toSet();
      setState(() {
        _clips = clips;
        _selectedIds.removeWhere((id) => !validIds.contains(id));
        if (_clips.isEmpty) {
          _isSelectionMode = false;
        }
        _isLoading = false;
      });
    }
  }

  void _enterSelectionMode([String? initialId]) {
    setState(() {
      _isSelectionMode = true;
      if (initialId != null) {
        _selectedIds.add(initialId);
      }
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelection(String recordingId) {
    setState(() {
      if (_selectedIds.contains(recordingId)) {
        _selectedIds.remove(recordingId);
      } else {
        _selectedIds.add(recordingId);
      }
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIds.length == _clips.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(_clips.map((c) => c.recordingId));
      }
    });
  }

  Future<void> _deleteClip(RecordedRaceClip clip) async {
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Recording?'),
        content: Text(
          'Remove "${clip.fileName}" from local device storage? This cannot be undone.',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.falseStartRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _cameraService.deleteRecording(clip);
      await _loadClips();
    }
  }

  Future<void> _deleteAllClips() async {
    if (_clips.isEmpty) return;
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete All Recordings?'),
        content: Text(
          'Remove all ${_clips.length} recorded video(s) from local device storage? This cannot be undone.',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_delete_all_recordings'),
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.falseStartRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      for (final clip in List<RecordedRaceClip>.from(_clips)) {
        await _cameraService.deleteRecording(clip);
      }
      _selectedIds.clear();
      _isSelectionMode = false;
      await _loadClips();
    }
  }

  Future<void> _deleteSelectedClips() async {
    if (_selectedIds.isEmpty) return;
    final selectedClips = _clips.where((c) => _selectedIds.contains(c.recordingId)).toList();
    if (selectedClips.isEmpty) return;
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Selected Recordings?'),
        content: Text(
          'Remove ${selectedClips.length} selected video(s) from local device storage? This cannot be undone.',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_delete_selected_recordings'),
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.falseStartRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Selected'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      for (final clip in selectedClips) {
        await _cameraService.deleteRecording(clip);
      }
      _selectedIds.clear();
      _isSelectionMode = false;
      await _loadClips();
    }
  }

  String _formatSize(int bytes) {
    if (bytes <= 0) return 'Simulated';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Future<void> _shareClip(RecordedRaceClip clip) async {
    final file = File(clip.filePath);
    if (clip.isSimulated || !file.existsSync()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No physical video file available on disk to share.'),
            backgroundColor: TrueLapColors.amberWarning,
          ),
        );
      }
      return;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(clip.filePath)],
          text: 'TrueLap Finish Recording: ${clip.discipline} (${clip.fileName})',
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Share error: $e'), backgroundColor: TrueLapColors.falseStartRed),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: _isSelectionMode
            ? IconButton(
                key: const Key('btn_cancel_selection'),
                icon: const Icon(Icons.close),
                tooltip: 'Cancel Selection',
                onPressed: _exitSelectionMode,
              )
            : null,
        title: Text(
          _isSelectionMode ? '${_selectedIds.length} Selected' : 'Recordings',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: _isSelectionMode
            ? [
                IconButton(
                  key: const Key('btn_select_all_recordings'),
                  icon: Icon(_selectedIds.length == _clips.length ? Icons.deselect : Icons.select_all),
                  tooltip: _selectedIds.length == _clips.length ? 'Deselect All' : 'Select All',
                  onPressed: _toggleSelectAll,
                ),
                TextButton.icon(
                  key: const Key('btn_delete_selected_recordings'),
                  style: TextButton.styleFrom(
                    foregroundColor: TrueLapColors.falseStartRed,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text('Delete (${_selectedIds.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: _selectedIds.isEmpty ? null : _deleteSelectedClips,
                ),
              ]
            : [
                if (_clips.isNotEmpty)
                  TextButton.icon(
                    key: const Key('btn_select_recordings'),
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.checklist, size: 18),
                    label: const Text('Select', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: () => _enterSelectionMode(),
                  ),
                if (_clips.isNotEmpty)
                  TextButton.icon(
                    key: const Key('btn_delete_all_recordings'),
                    style: TextButton.styleFrom(
                      foregroundColor: TrueLapColors.falseStartRed,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.delete_sweep, size: 18),
                    label: const Text('Delete All', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: _deleteAllClips,
                  ),
                IconButton(
                  key: const Key('btn_refresh_recordings'),
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh Recordings',
                  onPressed: _loadClips,
                ),
              ],
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _clips.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.video_library_outlined,
                          size: 64,
                          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No Race Recordings Yet',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'High-speed finish line videos are stored locally on this device.\n'
                          'Open Photo-Finish -> Live Camera -> tap REC VIDEO to record a heat.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _clips.length,
                  itemBuilder: (context, index) {
                    final clip = _clips[index];
                    final formattedDate = DateFormat('MMM d, yyyy • HH:mm:ss').format(clip.recordedAt);
                    final durationSec = (clip.durationMillis / 1000.0).toStringAsFixed(1);
                    final shortHash = clip.sha256Hash.length > 16
                        ? '${clip.sha256Hash.substring(0, 16)}...'
                        : clip.sha256Hash;

                    final isSelected = _selectedIds.contains(clip.recordingId);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
                        side: BorderSide(
                          color: isSelected ? colorScheme.primary : colorScheme.outline,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
                        onLongPress: () => _enterSelectionMode(clip.recordingId),
                        onTap: _isSelectionMode ? () => _toggleSelection(clip.recordingId) : null,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (_isSelectionMode) ...[
                                    Checkbox(
                                      key: Key('chk_select_clip_${clip.recordingId}'),
                                      value: isSelected,
                                      activeColor: colorScheme.primary,
                                      checkColor: colorScheme.onPrimary,
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      onChanged: (_) => _toggleSelection(clip.recordingId),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: TrueLapColors.softTint(
                                              context,
                                              TrueLapColors.primaryBlue,
                                              lightPastel: TrueLapColors.pastelBlue,
                                            ),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                              color: TrueLapColors.softBorder(context, TrueLapColors.primaryBlue),
                                            ),
                                          ),
                                          child: Text(
                                            clip.discipline,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: colorScheme.primary,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${durationSec}s • ${_formatSize(clip.fileSizeBytes)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    key: Key('btn_share_clip_${clip.recordingId}'),
                                    icon: Icon(Icons.share, color: colorScheme.primary, size: 20),
                                    tooltip: 'Share Recording',
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.all(6),
                                    constraints: const BoxConstraints(),
                                    onPressed: () => _shareClip(clip),
                                  ),
                                  IconButton(
                                    key: Key('btn_delete_clip_${clip.recordingId}'),
                                    icon: const Icon(Icons.delete_outline, color: TrueLapColors.falseStartRed, size: 20),
                                    tooltip: 'Delete Recording',
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.all(6),
                                    constraints: const BoxConstraints(),
                                    onPressed: () => _deleteClip(clip),
                                  ),
                                ],
                              ),
                            const SizedBox(height: 6),
                            Text(
                              clip.fileName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formattedDate,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'SHA-256: $shortHash',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                color: isDark ? TrueLapColors.emeraldVerified : TrueLapColors.deepTeal,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Path: ${clip.filePath}',
                              style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 10),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.end,
                              children: [
                                OutlinedButton.icon(
                                  key: Key('btn_share_row_${clip.recordingId}'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: colorScheme.onSurface,
                                    side: BorderSide(color: colorScheme.outline),
                                  ),
                                  icon: const Icon(Icons.share, size: 16),
                                  label: const Text('Share'),
                                  onPressed: () => _shareClip(clip),
                                ),
                                OutlinedButton.icon(
                                  key: Key('btn_play_clip_${clip.recordingId}'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: colorScheme.primary,
                                    side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.5)),
                                  ),
                                  icon: const Icon(Icons.play_arrow, size: 16),
                                  label: const Text('Play Video'),
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (_) => _VideoPreviewDialog(clip: clip),
                                    );
                                  },
                                ),
                                if (widget.onOpenInPhotoFinish != null)
                                  ElevatedButton.icon(
                                    key: Key('btn_open_clip_${clip.recordingId}'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isDark ? TrueLapColors.emeraldVerified : TrueLapColors.deepTeal,
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(Icons.slow_motion_video, size: 16),
                                    label: const Text('Review Winner'),
                                    onPressed: () => widget.onOpenInPhotoFinish!(clip),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    );
                  },
                ),
      ),
    );
  }
}

class _VideoPreviewDialog extends StatefulWidget {
  final RecordedRaceClip clip;

  const _VideoPreviewDialog({required this.clip});

  @override
  State<_VideoPreviewDialog> createState() => _VideoPreviewDialogState();
}

class _VideoPreviewDialogState extends State<_VideoPreviewDialog> {
  VideoPlayerController? _controller;
  bool _hasError = false;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final file = File(widget.clip.filePath);
    if (widget.clip.isSimulated || !file.existsSync()) {
      setState(() => _hasError = true);
      return;
    }
    try {
      final vc = VideoPlayerController.file(file);
      await vc.initialize();
      vc.addListener(() {
        if (mounted) setState(() {});
      });
      _controller = vc;
      await vc.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vc = _controller;
    final colorScheme = Theme.of(context).colorScheme;
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.clip.discipline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: colorScheme.onSurfaceVariant),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_hasError)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Video file unavailable on this device (simulated or moved).',
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              )
            else if (vc == null || !vc.value.isInitialized)
              const Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              )
            else ...[
              AspectRatio(
                aspectRatio: vc.value.aspectRatio,
                child: VideoPlayer(vc),
              ),
              const SizedBox(height: 8),
              Slider(
                value: vc.value.position.inMilliseconds
                    .toDouble()
                    .clamp(0, vc.value.duration.inMilliseconds.toDouble().clamp(1, double.infinity)),
                min: 0,
                max: vc.value.duration.inMilliseconds.toDouble().clamp(1, double.infinity),
                onChanged: (ms) => vc.seekTo(Duration(milliseconds: ms.round())),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: Icon(
                      vc.value.isPlaying ? Icons.pause : Icons.play_arrow,
                      color: colorScheme.onSurface,
                    ),
                    onPressed: () => vc.value.isPlaying ? vc.pause() : vc.play(),
                  ),
                  Flexible(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [0.25, 0.5, 1.0].map((s) {
                        final active = _speed == s;
                        return ChoiceChip(
                          label: Text('${s}x', style: const TextStyle(fontSize: 11)),
                          selected: active,
                          onSelected: (_) {
                            setState(() => _speed = s);
                            vc.setPlaybackSpeed(s);
                          },
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
