import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/photo_finish/evidence_package.dart';
import 'package:truelap/features/photo_finish/motion_playback_controller.dart';
import 'package:truelap/features/timing/timing_engine.dart';
import 'package:uuid/uuid.dart';

class FinishLineWorkspaceScreen extends StatefulWidget {
  final Event event;
  final Race race;
  final Heat heat;
  final MultiCameraSyncEngine cameraSyncEngine;
  final Function(EvidencePackage evidencePackage) onAdjudicationSubmitted;

  const FinishLineWorkspaceScreen({
    super.key,
    required this.event,
    required this.race,
    required this.heat,
    required this.cameraSyncEngine,
    required this.onAdjudicationSubmitted,
  });

  @override
  State<FinishLineWorkspaceScreen> createState() => _FinishLineWorkspaceScreenState();
}

class _FinishLineWorkspaceScreenState extends State<FinishLineWorkspaceScreen> {
  late MotionPlaybackController _controller;
  double _hairlineX = 0.52; // Normalized X coordinate of finish line in canvas
  SportFinishReferenceRule _selectedRule = SportFinishReferenceRule.athleticsTorsoPlane;
  bool _isSideBySideMode = false;
  final TextEditingController _notesController = TextEditingController(text: 'Torso leading edge verified at finish line vertical plane.');

  // Map of lane -> marked crossing frame
  final Map<int, int> _markedCrossingFrames = {};
  final Map<int, bool> _torsoAlignedConfirmations = {};
  AdjudicationOutcome _selectedOutcome = AdjudicationOutcome.closeFinishResolved;

  @override
  void initState() {
    super.initState();
    final primaryCam = widget.cameraSyncEngine.primaryCamera;
    final fps = primaryCam?.fps ?? 120;

    // Total 2400 frames ~ 20 seconds of video. Base finish around 11.42s = frame 1370
    _controller = MotionPlaybackController(
      totalFrames: 2400,
      fps: fps,
      t0StartFrame: 0,
      finishEstimateFrame: 1370,
      cameraId: primaryCam?.cameraId ?? 'cam_finish_inline',
      raceId: widget.race.id,
      initialFrame: 1370,
    );

    _controller.addListener(() {
      if (mounted) setState(() {});
    });

    // Initialize default markings for athletes in this heat
    for (final lane in widget.heat.lanes) {
      _torsoAlignedConfirmations[lane.laneNumber] = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _markCurrentFrameForLane(int laneNumber) {
    setState(() {
      _markedCrossingFrames[laneNumber] = _controller.state.currentFrame;
      _torsoAlignedConfirmations[laneNumber] = true;
    });
  }

  void _generateAndSubmitEvidence() {
    final state = _controller.state;
    final primaryCam = widget.cameraSyncEngine.primaryCamera;

    // Sort annotated crossings by crossing frame
    final List<AthleteCrossingAnnotation> crossings = [];
    final sortedLanes = List<Lane>.from(widget.heat.lanes)
      ..sort((a, b) {
        final frameA = _markedCrossingFrames[a.laneNumber] ?? 999999;
        final frameB = _markedCrossingFrames[b.laneNumber] ?? 999999;
        return frameA.compareTo(frameB);
      });

    int leaderElapsed = 0;
    if (sortedLanes.isNotEmpty && _markedCrossingFrames.containsKey(sortedLanes.first.laneNumber)) {
      leaderElapsed = ((_markedCrossingFrames[sortedLanes.first.laneNumber]! - state.t0StartFrame) * 1000) ~/ state.fps;
    }

    int rank = 1;
    for (final lane in sortedLanes) {
      final frame = _markedCrossingFrames[lane.laneNumber] ?? state.currentFrame;
      final elapsed = ((frame - state.t0StartFrame) * 1000) ~/ state.fps;
      final delta = elapsed - leaderElapsed;

      crossings.add(AthleteCrossingAnnotation(
        laneNumber: lane.laneNumber,
        bibNumber: lane.bibNumber,
        athleteName: lane.participantName,
        teamName: lane.teamName,
        crossingFrame: frame,
        elapsedMillis: elapsed,
        deltaFromLeaderMillis: delta,
        isTorsoAligned: _torsoAlignedConfirmations[lane.laneNumber] ?? false,
        recommendedRank: rank,
      ));
      rank++;
    }

    final evidence = EvidencePackage.createAndSeal(
      evidenceId: const Uuid().v4(),
      raceId: widget.race.id,
      heatId: widget.heat.id,
      cameraId: primaryCam?.cameraId ?? 'cam_finish_inline',
      originalVideoHash: 'sha256_mock_raw_stream_${widget.race.id}_${widget.heat.id}',
      selectedFrameNumber: state.currentFrame,
      videoTimestampMillis: state.elapsedMillisFromT0,
      formattedTimecode: state.timecode,
      finishLineReferenceX: _hairlineX,
      finishRule: _selectedRule,
      annotatedCrossings: crossings,
      adjudicationOutcome: _selectedOutcome,
      judgeComments: _notesController.text.trim(),
      judgeUserId: 'judge_fin_01',
      sealedAt: DateTime.now().toUtc(),
    );

    widget.onAdjudicationSubmitted(evidence);
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;
    final primaryCam = widget.cameraSyncEngine.primaryCamera;
    final secondaryCam = widget.cameraSyncEngine.secondaryCamera;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: Text('${widget.race.category} ${widget.race.discipline} — Heat ${widget.heat.heatNumber} Adjudication'),
        actions: [
          // Sync uncertainty badge
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: TrueLapColors.emeraldVerified.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: TrueLapColors.emeraldVerified),
            ),
            child: Row(
              children: [
                const Icon(Icons.sync, color: TrueLapColors.emeraldVerified, size: 16),
                const SizedBox(width: 6),
                Text(
                  'Sync Uncertainty: ±${widget.cameraSyncEngine.maxUncertaintyMillis.toStringAsFixed(1)}ms',
                  style: const TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('btn_toggle_split'),
            icon: Icon(_isSideBySideMode ? Icons.view_agenda : Icons.splitscreen),
            tooltip: 'Toggle Multi-Camera Split View',
            onPressed: () {
              setState(() => _isSideBySideMode = !_isSideBySideMode);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top Workspace: Video Canvas & Controls
            Expanded(
              flex: 5,
              child: Row(
                children: [
                  // Primary Camera Canvas
                  Expanded(
                    flex: _isSideBySideMode ? 5 : 7,
                    child: Container(
                      color: const Color(0xFF0B132B),
                      child: Stack(
                        children: [
                          InteractiveViewer(
                            minScale: 1.0,
                            maxScale: 5.0,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _FinishCanvasPainter(
                                      currentFrame: state.currentFrame,
                                      t0Frame: state.t0StartFrame,
                                      hairlineX: _hairlineX,
                                      lanes: widget.heat.lanes,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Interactive Draggable Hairline
                          Positioned(
                            left: MediaQuery.of(context).size.width * (_isSideBySideMode ? 0.35 : 0.45) * _hairlineX,
                            top: 0,
                            bottom: 0,
                            child: GestureDetector(
                              onHorizontalDragUpdate: (details) {
                                setState(() {
                                  _hairlineX = (_hairlineX + details.primaryDelta! / 400).clamp(0.05, 0.95);
                                });
                              },
                              child: Container(
                                width: 24,
                                color: Colors.transparent,
                                child: Center(
                                  child: Container(
                                    width: 2.5,
                                    color: TrueLapColors.falseStartRed,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // Timecode & Frame Telemetry HUD
                          Positioned(
                            top: 12,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.85),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: TrueLapColors.electricBlue),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'TIMECODE: ${state.timecode}',
                                    style: TrueLapTheme.timingDisplay(fontSize: 18),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'FRAME: #${state.currentFrame} / ${state.totalFrames} | ${state.fps} FPS',
                                    style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                  Text(
                                    'CAM: ${primaryCam?.cameraName ?? 'Camera A'} (${primaryCam?.perspective.name ?? 'Side View'})',
                                    style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Optional Secondary Multi-Camera Stream (Side-by-Side View)
                  if (_isSideBySideMode)
                    Expanded(
                      flex: 5,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFF131B2E),
                          border: Border(left: BorderSide(color: Color(0xFF334155), width: 2)),
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _SecondaryCameraPainter(
                                  currentFrame: state.currentFrame,
                                  cameraName: secondaryCam?.cameraName ?? 'Camera B (Frontal Bib View)',
                                ),
                              ),
                            ),
                            Positioned(
                              top: 12,
                              left: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.8),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  secondaryCam?.cameraName ?? 'Camera B: Frontal Bib View (60 FPS)',
                                  style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12),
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

            // Motion Playback Controls Strip
            Container(
              color: const Color(0xFF1E293B),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  // Play/Pause
                  IconButton(
                    key: const Key('btn_play_pause'),
                    icon: Icon(state.isPlaying ? Icons.pause_circle : Icons.play_circle, color: TrueLapColors.electricBlue, size: 36),
                    onPressed: () {
                      if (state.isPlaying) {
                        _controller.pause();
                      } else {
                        _controller.play();
                      }
                    },
                  ),
                  IconButton(
                    key: const Key('btn_restart'),
                    icon: const Icon(Icons.restart_alt, color: Colors.white),
                    tooltip: 'Restart to T0',
                    onPressed: () => _controller.restart(),
                  ),

                  // Stepping controls
                  IconButton(
                    key: const Key('btn_step_back_10'),
                    icon: const Icon(Icons.fast_rewind),
                    tooltip: '-10 Frames',
                    onPressed: () => _controller.stepFrame(-10),
                  ),
                  IconButton(
                    key: const Key('btn_step_back_1'),
                    icon: const Icon(Icons.arrow_left, size: 32),
                    tooltip: '-1 Frame (Exact Step)',
                    onPressed: () => _controller.stepFrame(-1),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF334155)),
                    ),
                    child: Text(
                      '#${state.currentFrame}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  IconButton(
                    key: const Key('btn_step_fwd_1'),
                    icon: const Icon(Icons.arrow_right, size: 32),
                    tooltip: '+1 Frame (Exact Step)',
                    onPressed: () => _controller.stepFrame(1),
                  ),
                  IconButton(
                    key: const Key('btn_step_fwd_10'),
                    icon: const Icon(Icons.fast_forward),
                    tooltip: '+10 Frames',
                    onPressed: () => _controller.stepFrame(10),
                  ),

                  const SizedBox(width: 12),
                  // Timeline scrubber
                  Expanded(
                    child: Slider(
                      key: const Key('slider_scrubber'),
                      value: state.currentFrame.toDouble(),
                      min: 0,
                      max: state.totalFrames.toDouble(),
                      activeColor: TrueLapColors.electricBlue,
                      inactiveColor: const Color(0xFF475569),
                      onChanged: (val) {
                        _controller.seekToFrame(val.round());
                      },
                    ),
                  ),

                  // Playback speed selector chips
                  const Text('Speed:', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12)),
                  const SizedBox(width: 6),
                  _buildSpeedChip(1.0, '1.0x'),
                  _buildSpeedChip(0.5, '0.5x'),
                  _buildSpeedChip(0.25, '0.25x'),
                  _buildSpeedChip(0.1, '0.1x'),
                ],
              ),
            ),

            // Bottom Adjudication Workspace & Crossing Marker
            Expanded(
              flex: 4,
              child: Container(
                color: const Color(0xFF0F172A),
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    // Athlete Crossing Comparison Table
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text(
                                  'ATHLETE CROSSINGS & TORSO ALIGNMENT',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: TrueLapColors.textMuted, letterSpacing: 0.8),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Finish Rule dropdown
                              DropdownButton<SportFinishReferenceRule>(
                                value: _selectedRule,
                                dropdownColor: const Color(0xFF1E293B),
                                style: const TextStyle(color: Colors.white, fontSize: 11),
                                underline: const SizedBox(),
                                items: const [
                                  DropdownMenuItem(value: SportFinishReferenceRule.athleticsTorsoPlane, child: Text('Athletics (WA Torso)')),
                                  DropdownMenuItem(value: SportFinishReferenceRule.cyclingFrontWheelLeadingEdge, child: Text('Cycling (Wheel)')),
                                  DropdownMenuItem(value: SportFinishReferenceRule.skatingBladeTip, child: Text('Skating (Blade)')),
                                  DropdownMenuItem(value: SportFinishReferenceRule.swimmingTouchPad, child: Text('Swimming (Touchpad)')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedRule = val);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: ListView.builder(
                              itemCount: widget.heat.lanes.length,
                              itemBuilder: (context, index) {
                                final lane = widget.heat.lanes[index];
                                return _buildLaneCrossingRow(lane);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),

                    const VerticalDivider(color: Color(0xFF334155), width: 24),

                    // Judge Decision & Sign-off Panel
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'ADJUDICATION & EVIDENCE SEAL',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: TrueLapColors.textMuted, letterSpacing: 1.0),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<AdjudicationOutcome>(
                            key: const Key('dropdown_outcome'),
                            value: _selectedOutcome,
                            isExpanded: true,
                            dropdownColor: const Color(0xFF1E293B),
                            decoration: const InputDecoration(
                              labelText: 'Adjudication Decision',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            items: const [
                              DropdownMenuItem(value: AdjudicationOutcome.closeFinishResolved, child: Text('Close Finish — Resolved by Photo')),
                              DropdownMenuItem(value: AdjudicationOutcome.clearWinner, child: Text('Clear Separation')),
                              DropdownMenuItem(value: AdjudicationOutcome.deadHeatTie, child: Text('Dead Heat Tie (Rule 167)')),
                              DropdownMenuItem(value: AdjudicationOutcome.insufficientEvidence, child: Text('Insufficient Evidence')),
                            ],
                            onChanged: (val) {
                              if (val != null) setState(() => _selectedOutcome = val);
                            },
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: TextField(
                              key: const Key('input_notes'),
                              controller: _notesController,
                              maxLines: 2,
                              style: const TextStyle(fontSize: 12),
                              decoration: const InputDecoration(
                                labelText: 'Judge Observations & Comments',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.all(10),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton.icon(
                            key: const Key('btn_seal_and_submit'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: TrueLapColors.emeraldVerified,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            icon: const Icon(Icons.verified, color: Colors.white),
                            label: const Text('SUBMIT EVIDENCE TO REFEREE', style: TextStyle(fontWeight: FontWeight.w900)),
                            onPressed: _generateAndSubmitEvidence,
                          ),
                        ],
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

  Widget _buildSpeedChip(double speed, String label) {
    final isSelected = _controller.state.playbackSpeed == speed;
    return GestureDetector(
      onTap: () => _controller.setPlaybackSpeed(speed),
      child: Container(
        margin: const EdgeInsets.only(left: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? TrueLapColors.electricBlue : const Color(0xFF334155),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : TrueLapColors.textMuted,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildLaneCrossingRow(Lane lane) {
    final markedFrame = _markedCrossingFrames[lane.laneNumber];
    final isMarked = markedFrame != null;
    final elapsedMillis = isMarked
        ? ((markedFrame - _controller.state.t0StartFrame) * 1000) ~/ _controller.state.fps
        : 0;

    return Card(
      color: const Color(0xFF1E293B),
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: TrueLapColors.electricBlue,
              child: Text('L${lane.laneNumber}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('#${lane.bibNumber} — ${lane.participantName}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(lane.teamName, style: const TextStyle(fontSize: 11, color: TrueLapColors.textMuted)),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                isMarked ? '${TimingEngine.formatElapsed(elapsedMillis)}s (f#$markedFrame)' : 'Not Marked',
                style: TextStyle(
                  color: isMarked ? Colors.white : Colors.amber,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            ElevatedButton(
              key: Key('btn_mark_lane_${lane.laneNumber}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: isMarked ? const Color(0xFF334155) : TrueLapColors.electricBlue,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              onPressed: () => _markCurrentFrameForLane(lane.laneNumber),
              child: Text(isMarked ? 'Update f#' : 'Mark Crossing', style: const TextStyle(fontSize: 11)),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinishCanvasPainter extends CustomPainter {
  final int currentFrame;
  final int t0Frame;
  final double hairlineX;
  final List<Lane> lanes;

  _FinishCanvasPainter({
    required this.currentFrame,
    required this.t0Frame,
    required this.hairlineX,
    required this.lanes,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final laneHeight = size.height / (lanes.isEmpty ? 8 : lanes.length);
    final laneDividerPaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;

    // Draw track lanes
    for (int i = 0; i <= lanes.length; i++) {
      canvas.drawLine(Offset(0, i * laneHeight), Offset(size.width, i * laneHeight), laneDividerPaint);
    }

    // Draw Simulated Athletes moving across frame
    for (int i = 0; i < lanes.length; i++) {
      final lane = lanes[i];
      // Simulated athlete X position based on frame
      // Runners cross finish line around frame 1370 - 1375
      final baseCrossingFrame = 1370 + (i * 2);
      final progress = (currentFrame - (baseCrossingFrame - 60)) / 120.0;
      final athleteX = (progress * size.width).clamp(0.0, size.width);
      final athleteY = (i * laneHeight) + (laneHeight / 2);

      final runnerPaint = Paint()
        ..color = i == 0 ? Colors.green : i == 1 ? Colors.blue : Colors.amber;

      // Draw torso point
      canvas.drawCircle(Offset(athleteX, athleteY), 12, runnerPaint);

      // Label with bib
      final textPainter = TextPainter(
        text: TextSpan(
          text: '#${lane.bibNumber}',
          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(canvas, Offset(athleteX - 10, athleteY - 6));
    }
  }

  @override
  bool shouldRepaint(covariant _FinishCanvasPainter oldDelegate) =>
      oldDelegate.currentFrame != currentFrame || oldDelegate.hairlineX != hairlineX;
}

class _SecondaryCameraPainter extends CustomPainter {
  final int currentFrame;
  final String cameraName;

  _SecondaryCameraPainter({required this.currentFrame, required this.cameraName});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.fill;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), paint);

    final linePaint = Paint()
      ..color = const Color(0xFF475569)
      ..strokeWidth = 2.0;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), linePaint);
  }

  @override
  bool shouldRepaint(covariant _SecondaryCameraPainter oldDelegate) =>
      oldDelegate.currentFrame != currentFrame;
}
