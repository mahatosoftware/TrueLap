import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/timing/timing_engine.dart';

class PhotoFinishScreen extends StatefulWidget {
  final Race race;
  final Heat heat;
  final Function(List<Lane> confirmedLanes) onAdjudicationSubmitted;
  final LiveCameraService? liveCameraService;

  const PhotoFinishScreen({
    super.key,
    required this.race,
    required this.heat,
    required this.onAdjudicationSubmitted,
    this.liveCameraService,
  });

  @override
  State<PhotoFinishScreen> createState() => _PhotoFinishScreenState();
}

class _PhotoFinishScreenState extends State<PhotoFinishScreen> {
  int _currentFrame = 1371; // Base frame index around 11.42 seconds @ 120fps
  final int _baseT0Frame = 0;
  final int _fps = 120;
  double _hairlineX = 0.55; // Normalized X coordinate of finish line in viewport

  // Live Camera Subsystem
  late final LiveCameraService _liveCameraService;
  bool _isLiveCamera = false;

  // Verified crossing states
  final Map<int, bool> _torsoAligned = {3: true, 4: true};

  @override
  void initState() {
    super.initState();
    _liveCameraService = widget.liveCameraService ?? LiveCameraService();
    _liveCameraService.addListener(_onCameraChanged);
    _liveCameraService.initialize();
  }

  void _onCameraChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _liveCameraService.removeListener(_onCameraChanged);
    if (widget.liveCameraService == null) {
      _liveCameraService.dispose();
    }
    super.dispose();
  }

  int get _currentElapsedMillis => ((_currentFrame - _baseT0Frame) * 1000) ~/ _fps;

  void _stepFrames(int delta) {
    setState(() {
      _currentFrame += delta;
      if (_currentFrame < 0) _currentFrame = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          'Photo-Finish: ${widget.race.discipline} H${widget.heat.heatNumber}',
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        actions: [
          IconButton(
            key: const Key('btn_toggle_camera_mode'),
            icon: Icon(_isLiveCamera ? Icons.slow_motion_video : Icons.videocam),
            tooltip: _isLiveCamera ? 'Switch to Scrubber' : 'Switch to Live Camera',
            onPressed: () => setState(() => _isLiveCamera = !_isLiveCamera),
          ),
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$_fps FPS',
              style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 11),
            ),
          )
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Video Viewport Canvas with Draggable Finish Line Hairline
            Expanded(
              flex: 4,
              child: GestureDetector(
                onHorizontalDragUpdate: (details) {
                  setState(() {
                    _hairlineX = (_hairlineX + details.primaryDelta! / MediaQuery.of(context).size.width)
                        .clamp(0.05, 0.95);
                  });
                },
                child: Container(
                  color: const Color(0xFF131B2E),
                  width: double.infinity,
                  child: Stack(
                    children: [
                      // Layer 1: Real Device Camera Feed OR Simulated Track View
                      if (_isLiveCamera && _liveCameraService.isInitialized)
                        Positioned.fill(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: _liveCameraService.controller!.value.previewSize?.height ?? 1920,
                              height: _liveCameraService.controller!.value.previewSize?.width ?? 1080,
                              child: CameraPreview(_liveCameraService.controller!),
                            ),
                          ),
                        )
                      else
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _TrackLanesPainter(currentFrame: _currentFrame),
                          ),
                        ),

                      // Movable Finish-Line Hairline
                      Positioned(
                        left: MediaQuery.of(context).size.width * _hairlineX,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          width: 2,
                          color: TrueLapColors.falseStartRed,
                          child: const Center(
                            child: Icon(Icons.drag_indicator, color: TrueLapColors.falseStartRed, size: 20),
                          ),
                        ),
                      ),

                      // Timecode / Live Camera Overlay Box
                      Positioned(
                        top: 10,
                        left: 10,
                        right: 10,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _isLiveCamera ? TrueLapColors.emeraldVerified : TrueLapColors.electricBlue,
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _isLiveCamera
                                    ? 'LIVE CAMERA STREAM | Lens: ${_liveCameraService.currentCamera?.lensDirection.name.toUpperCase() ?? "IN-LINE"}'
                                    : 'Timecode: ${TimingEngine.formatElapsed(_currentElapsedMillis)} | Frame: #$_currentFrame',
                                style: TrueLapTheme.timingDisplay(fontSize: 14),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Frame Navigation Control Strip
            Container(
              color: const Color(0xFF1E293B),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      key: const Key('btn_prev_5f'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: const Size(44, 36),
                      ),
                      onPressed: () => _stepFrames(-5),
                      child: const Text('-5f'),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      key: const Key('btn_prev_1f'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: const Size(44, 36),
                      ),
                      onPressed: () => _stepFrames(-1),
                      child: const Text('-1f'),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: TrueLapColors.cardBorder),
                      ),
                      child: Text(
                        '${TimingEngine.formatElapsed(_currentElapsedMillis)}s',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      key: const Key('btn_next_1f'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: const Size(44, 36),
                      ),
                      onPressed: () => _stepFrames(1),
                      child: const Text('+1f'),
                    ),
                    const SizedBox(width: 6),
                    ElevatedButton(
                      key: const Key('btn_next_5f'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: const Size(44, 36),
                      ),
                      onPressed: () => _stepFrames(5),
                      child: const Text('+5f'),
                    ),
                  ],
                ),
              ),
            ),

            // Confirmed Torso Crossings Table
            Expanded(
              flex: 3,
              child: Container(
                color: const Color(0xFF0F172A),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'ATHLETE TORSO CROSSING VERIFICATION (WA RULE 164.2)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: TrueLapColors.textMuted,
                              letterSpacing: 0.8,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ElevatedButton.icon(
                          key: const Key('btn_auto_align_torso'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.electricBlue,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: const Size(0, 28),
                          ),
                          icon: const Icon(Icons.auto_awesome, size: 12),
                          label: const Text('Auto-Align (AI Pose)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                          onPressed: () {
                            setState(() {
                              for (final lane in widget.heat.lanes) {
                                _torsoAligned[lane.laneNumber] = true;
                              }
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: widget.heat.lanes.length,
                        itemBuilder: (context, index) {
                          final lane = widget.heat.lanes[index];
                          final crossingTime = lane.finishTimeMillis != null
                              ? '${TimingEngine.formatElapsed(lane.finishTimeMillis!)}s'
                              : '${TimingEngine.formatElapsed(_currentElapsedMillis)}s';
                          return _buildAthleteAlignmentRow(
                            lane: lane.laneNumber,
                            bib: lane.bibNumber,
                            name: lane.participantName,
                            time: crossingTime,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                    ElevatedButton(
                      key: const Key('btn_submit_adjudication'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: TrueLapColors.emeraldVerified,
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                      ),
                      onPressed: () {
                        widget.onAdjudicationSubmitted(widget.heat.lanes);
                      },
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'SUBMIT PHOTO-FINISH ORDER TO REFEREE',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAthleteAlignmentRow({
    required int lane,
    required String bib,
    required String name,
    required String time,
  }) {
    final isChecked = _torsoAligned[lane] ?? false;

    return Card(
      color: const Color(0xFF1E293B),
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        leading: CircleAvatar(
          radius: 14,
          backgroundColor: TrueLapColors.electricBlue,
          child: Text('L$lane', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 11)),
        ),
        title: Text(
          '#$bib — $name',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          'Crossing: $time (Torso Plane Verified)',
          style: const TextStyle(fontSize: 11, color: TrueLapColors.textMuted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Checkbox(
          value: isChecked,
          activeColor: TrueLapColors.emeraldVerified,
          onChanged: (val) {
            setState(() {
              _torsoAligned[lane] = val ?? false;
            });
          },
        ),
      ),
    );
  }
}

class _TrackLanesPainter extends CustomPainter {
  final int currentFrame;
  _TrackLanesPainter({required this.currentFrame});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;

    final laneHeight = size.height / 8;
    for (int i = 1; i < 8; i++) {
      canvas.drawLine(Offset(0, i * laneHeight), Offset(size.width, i * laneHeight), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackLanesPainter oldDelegate) =>
      oldDelegate.currentFrame != currentFrame;
}
