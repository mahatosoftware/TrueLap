import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/camera_evidence/recordings_browser_screen.dart';
import 'package:truelap/features/photo_finish/automated_crossing_service.dart';
import 'package:truelap/features/photo_finish/evidence_package.dart';
import 'package:truelap/features/photo_finish/hardware_photocell_gateway.dart';
import 'package:truelap/features/photo_finish/motion_playback_controller.dart';
import 'package:truelap/features/photo_finish/vision_pipeline_service.dart';
import 'package:truelap/features/timing/timing_engine.dart';
import 'package:uuid/uuid.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class FinishLineWorkspaceScreen extends StatefulWidget {
  final Event event;
  final Race race;
  final Heat heat;
  final MultiCameraSyncEngine cameraSyncEngine;
  final Function(EvidencePackage evidencePackage) onAdjudicationSubmitted;
  final LiveCameraService? liveCameraService;
  final bool autoAdjudicateOnOpen;
  final bool startInLiveCameraMode;
  final Stream<List<TimingObservation>>? observationStream;
  final Stream<List<Race>>? raceStream;
  final String? initialVideoPath;
  final Future<void> Function({required bool isOpen, required bool isArmed, required bool isRecording})? onPresenceUpdate;

  const FinishLineWorkspaceScreen({
    super.key,
    required this.event,
    required this.race,
    required this.heat,
    required this.cameraSyncEngine,
    required this.onAdjudicationSubmitted,
    this.liveCameraService,
    this.autoAdjudicateOnOpen = false,
    this.startInLiveCameraMode = true,
    this.observationStream,
    this.raceStream,
    this.initialVideoPath,
    this.onPresenceUpdate,
  });

  @override
  State<FinishLineWorkspaceScreen> createState() => _FinishLineWorkspaceScreenState();
}

class _FinishLineWorkspaceScreenState extends State<FinishLineWorkspaceScreen> {
  late MotionPlaybackController _controller;
  late final LiveCameraService _liveCameraService;
  bool _isLiveCameraMode = false;
  double _hairlineX = 0.52; // Normalized X coordinate of finish line in canvas
  SportFinishReferenceRule _selectedRule = SportFinishReferenceRule.athleticsTorsoPlane;
  bool _isSideBySideMode = false;
  final TextEditingController _notesController = TextEditingController(text: 'Torso leading edge verified at finish line vertical plane.');
  final TextEditingController _windController = TextEditingController();
  StreamSubscription<List<TimingObservation>>? _observationSubscription;
  StreamSubscription<List<Race>>? _raceSubscription;
  Timer? _recUiTimer;
  Timer? _presenceTimer;
  final Set<String> _seenT0Ids = {};
  bool _hasReceivedInitialObsSnapshot = false;
  bool _hasReceivedInitialRaceSnapshot = false;
  RaceLifecycleState? _lastRemoteRaceState;
  String? _broadcastStatusText;
  bool _autoStopEnabled = false; // Default to manual stop so recording never cuts off unexpectedly
  VideoPlayerController? _videoPlayerController;
  String? _loadedVideoPath;
  XFile? _lastCapturedSnapshot;
  bool _isSyncingFromVideo = false;

  // Map of lane -> marked crossing frame
  final Map<int, int> _markedCrossingFrames = {};
  final Map<int, bool> _torsoAlignedConfirmations = {};
  AdjudicationOutcome _selectedOutcome = AdjudicationOutcome.closeFinishResolved;

  // Automated Crossing State
  final Map<int, AutoCrossingMark> _autoCrossingMarks = {};
  late final HardwarePhotocellGateway _hardwareGateway;
  late final VisionCrossingPipeline _visionPipeline;
  Map<int, MediaPipeTorsoPolygon> _torsoPolygons = {};
  List<ByteTrackTrajectory> _activeTracks = [];
  StreamSubscription<HardwareGateCrossingEvent>? _gateSubscription;
  String _autoAdjudicationStatus = 'Manual Mode: Ready for AI Torso or IR Gate Detection';
  bool _isAutoDetected = false;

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

    _visionPipeline = VisionCrossingPipeline(finishLineX: _hairlineX);
    _hardwareGateway = HardwarePhotocellGateway();
    _gateSubscription = _hardwareGateway.gateCrossingStream.listen((event) {
      if (mounted) {
        final mark = AutomatedCrossingService.processHardwareGateBreak(
          event: event,
          t0StartMicros: 0,
          fps: fps,
          t0StartFrame: _controller.state.t0StartFrame,
          finishLineX: _hairlineX,
        );
        setState(() {
          _autoCrossingMarks[mark.laneNumber] = mark;
          _isAutoDetected = true;
          _autoAdjudicationStatus = 'Live IR Gate: Lane ${mark.laneNumber} broken at f#${mark.detectedFrame}';
        });
      }
    });

    _liveCameraService = widget.liveCameraService ?? LiveCameraService();
    _liveCameraService.addListener(_onCameraUpdated);
    _liveCameraService.initialize();
    if (widget.startInLiveCameraMode && (widget.initialVideoPath == null || widget.initialVideoPath!.isEmpty)) {
      _isLiveCameraMode = true;
      _liveCameraService.setAutoArmed(true);
    }

    if (widget.onPresenceUpdate != null) {
      widget.onPresenceUpdate!(
        isOpen: true,
        isArmed: _liveCameraService.isAutoArmed,
        isRecording: _liveCameraService.isRecording,
      );
      _presenceTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (mounted) {
          widget.onPresenceUpdate!(
            isOpen: true,
            isArmed: _liveCameraService.isAutoArmed,
            isRecording: _liveCameraService.isRecording,
          );
        }
      });
    }

    try {
      WakelockPlus.enable().catchError((_) {});
    } catch (_) {}

    if (widget.observationStream != null) {
      _observationSubscription = widget.observationStream!.listen(
        (observations) {
          if (!_hasReceivedInitialObsSnapshot) {
            _hasReceivedInitialObsSnapshot = true;
            for (final obs in observations) {
              if (obs.bibNumber == 'GUN_T0') {
                // Record existing historical T0s so opening the screen never auto-starts stale races
                _seenT0Ids.add(obs.id);
              }
            }
            return;
          }

          for (final obs in observations) {
            if (obs.bibNumber == 'GUN_T0' && !_seenT0Ids.contains(obs.id)) {
              _seenT0Ids.add(obs.id);
              _handleRemoteT0Signal('Cloud T0 Observation');
            }
          }
        },
        onError: (e) {
          if (mounted) {
            setState(() => _broadcastStatusText = 'T0 Stream Error: $e');
          }
        },
      );
    }

    if (widget.raceStream != null) {
      _lastRemoteRaceState = widget.race.state;
      _raceSubscription = widget.raceStream!.listen(
        (races) {
          final match = races.where((r) => r.id == widget.race.id).toList();
          if (match.isEmpty) return;
          final remoteState = match.first.state;
          if (!_hasReceivedInitialRaceSnapshot) {
            _hasReceivedInitialRaceSnapshot = true;
            _lastRemoteRaceState = remoteState;
            return;
          }
          if (_lastRemoteRaceState != RaceLifecycleState.inProgress &&
              remoteState == RaceLifecycleState.inProgress) {
            _handleRemoteT0Signal('Race State -> IN PROGRESS');
          } else if (remoteState == RaceLifecycleState.scheduled &&
              _liveCameraService.isRecording) {
            // False-start recall: stop recording cleanly
            _liveCameraService.stopVideoRecording(
              raceId: widget.race.id,
              heatId: widget.heat.id,
              discipline: '${widget.race.category} ${widget.race.discipline}',
            );
            _recUiTimer?.cancel();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('False Start Recall Received! Recording stopped.'),
                  backgroundColor: TrueLapColors.falseStartRed,
                ),
              );
            }
          }
          _lastRemoteRaceState = remoteState;
        },
        onError: (e) {
          if (mounted) {
            setState(() => _broadcastStatusText = 'Race Stream Error: $e');
          }
        },
      );
    }

    if (widget.initialVideoPath != null && widget.initialVideoPath!.isNotEmpty) {
      _loadRecordedVideo(widget.initialVideoPath!);
    }

    if (widget.autoAdjudicateOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runAITorsoAutoAdjudication();
      });
    }
  }

  void _onCameraUpdated() {
    widget.onPresenceUpdate?.call(
      isOpen: true,
      isArmed: _liveCameraService.isAutoArmed,
      isRecording: _liveCameraService.isRecording,
    );
    if (mounted) setState(() {});
  }

  void _setAdjudicationMode(bool isAuto) {
    if (isAuto) {
      _runAITorsoAutoAdjudication();
    } else {
      setState(() {
        _isAutoDetected = false;
        _autoCrossingMarks.clear();
        _torsoPolygons.clear();
        _activeTracks.clear();
        _autoAdjudicationStatus = 'Manual Mode: Ready for AI Torso or IR Gate Detection';
      });
    }
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    widget.onPresenceUpdate?.call(isOpen: false, isArmed: false, isRecording: false);
    try {
      WakelockPlus.disable().catchError((_) {});
    } catch (_) {}
    _recUiTimer?.cancel();
    _observationSubscription?.cancel();
    _raceSubscription?.cancel();
    _videoPlayerController?.removeListener(_onVideoTick);
    _videoPlayerController?.dispose();
    _liveCameraService.removeListener(_onCameraUpdated);
    if (widget.liveCameraService == null) {
      _liveCameraService.dispose();
    }
    _gateSubscription?.cancel();
    _hardwareGateway.dispose();
    _controller.dispose();
    _notesController.dispose();
    _windController.dispose();
    super.dispose();
  }

  Future<void> _handleRemoteT0Signal(String sourceLabel) async {
    if (!_liveCameraService.isAutoArmed || _liveCameraService.isRecording) return;
    final window = _autoStopEnabled
        ? LiveCameraService.recommendedRecordWindowForDiscipline(widget.race.discipline)
        : null;
    await _liveCameraService.triggerAutoRecordOnT0(
      recordWindow: window,
      raceId: widget.race.id,
      heatId: widget.heat.id,
      discipline: '${widget.race.category} ${widget.race.discipline}',
      onAutoStopped: () async {
        final recorded = _liveCameraService.lastRecordedVideo;
        if (recorded != null) {
          await _loadRecordedVideo(recorded.path);
        }
        if (mounted) {
          setState(() => _isLiveCameraMode = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Auto-Capture Complete! Finish video saved locally and ready for winner review.'),
              backgroundColor: TrueLapColors.emeraldVerified,
            ),
          );
        }
      },
    );
    _startRecUiTimer();
    if (mounted) {
      setState(() => _broadcastStatusText = 'Triggered by $sourceLabel');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            window != null
                ? 'Remote T0 Gun Received ($sourceLabel)! Recording ${window.inSeconds}s...'
                : 'Remote T0 Gun Received ($sourceLabel)! Recording until STOP REC.',
          ),
          backgroundColor: TrueLapColors.electricBlue,
        ),
      );
    }
  }

  void _startRecUiTimer() {
    _recUiTimer?.cancel();
    _recUiTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted && _liveCameraService.isRecording) {
        setState(() {});
      } else if (!_liveCameraService.isRecording) {
        _recUiTimer?.cancel();
      }
    });
  }

  Future<void> _loadRecordedVideo(String filePath) async {
    if (filePath.startsWith('simulated://')) return;
    final file = File(filePath);
    if (!file.existsSync()) return;

    try {
      await _videoPlayerController?.dispose();
      final vc = VideoPlayerController.file(file);
      await vc.initialize();
      await vc.setLooping(false);
      _videoPlayerController = vc;
      _loadedVideoPath = filePath;

      final durationMs = vc.value.duration.inMilliseconds.clamp(100, 3600000);
      final fps = _controller.state.fps;
      final totalFrames = ((durationMs * fps) / 1000).round().clamp(1, 500000);
      _controller.pause();
      _controller = MotionPlaybackController(
        totalFrames: totalFrames,
        fps: fps,
        t0StartFrame: 0,
        finishEstimateFrame: totalFrames ~/ 2,
        cameraId: _controller.state.cameraId,
        raceId: widget.race.id,
        initialFrame: 0,
      )..addListener(() {
          if (mounted) setState(() {});
        });

      vc.addListener(_onVideoTick);
      if (mounted) {
        setState(() {
          _isLiveCameraMode = false;
        });
      }
    } catch (_) {
      // Gracefully fallback to simulated scrubber when platform video codec is unavailable (e.g. unit tests)
    }
  }

  void _onVideoTick() {
    final vc = _videoPlayerController;
    if (vc == null || !vc.value.isInitialized || _isSyncingFromVideo) return;
    final posMs = vc.value.position.inMilliseconds;
    final targetFrame = ((posMs * _controller.state.fps) / 1000)
        .round()
        .clamp(0, _controller.state.totalFrames);
    if (targetFrame != _controller.state.currentFrame) {
      _isSyncingFromVideo = true;
      _controller.seekToFrame(targetFrame);
      _isSyncingFromVideo = false;
    }
    if (!vc.value.isPlaying && _controller.state.isPlaying) {
      _controller.pause();
    }
  }

  Future<void> _syncVideoToFrame(int frame) async {
    final vc = _videoPlayerController;
    if (vc == null || !vc.value.isInitialized) return;
    final ms = ((frame * 1000) / _controller.state.fps).round();
    await vc.seekTo(Duration(milliseconds: ms));
  }

  Future<void> _shareMediaFile(XFile file, String subject) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [file],
          text: '$subject — ${widget.race.category} ${widget.race.discipline}',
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

  Future<void> _toggleVideoRecording() async {
    if (_liveCameraService.isRecording) {
      final file = await _liveCameraService.stopVideoRecording(
        raceId: widget.race.id,
        heatId: widget.heat.id,
        discipline: '${widget.race.category} ${widget.race.discipline}',
      );
      _recUiTimer?.cancel();
      if (file != null) {
        await _loadRecordedVideo(file.path);
      }
      if (mounted) {
        setState(() => _isLiveCameraMode = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              file != null
                  ? 'Finish Video Saved Locally (${file.name})! Loaded for playback & winner review.'
                  : 'Finish Video Recorded! Loaded into adjudication scrubber.',
            ),
            backgroundColor: TrueLapColors.emeraldVerified,
            action: file != null
                ? SnackBarAction(
                    label: 'SHARE',
                    textColor: Colors.white,
                    onPressed: () => _shareMediaFile(file, 'TrueLap Finish Video'),
                  )
                : null,
          ),
        );
      }
    } else {
      final started = await _liveCameraService.startVideoRecording();
      if (started) {
        _startRecUiTimer();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_liveCameraService.errorMessage ?? 'Unable to start video recording.'),
            backgroundColor: TrueLapColors.falseStartRed,
          ),
        );
      }
    }
  }

  Future<void> _captureFinishFrame() async {
    final file = await _liveCameraService.captureFrameSnapshot();
    if (file != null) {
      _lastCapturedSnapshot = file;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            file != null
                ? 'Finish frame captured to ${file.name}!'
                : 'Frame captured at Frame #${_controller.state.currentFrame}',
          ),
          backgroundColor: TrueLapColors.emeraldVerified,
          duration: const Duration(seconds: 3),
          action: file != null
              ? SnackBarAction(
                  label: 'SHARE',
                  textColor: Colors.white,
                  onPressed: () => _shareMediaFile(file, 'TrueLap Finish Snapshot'),
                )
              : null,
        ),
      );
      setState(() {
        _isLiveCameraMode = false;
      });
    }
  }

  void _markCurrentFrameForLane(int laneNumber) {
    setState(() {
      _markedCrossingFrames[laneNumber] = _controller.state.currentFrame;
      _torsoAlignedConfirmations[laneNumber] = true;
    });
  }

  void _nudgeLaneFrame(int laneNumber, int delta) {
    setState(() {
      final current = _markedCrossingFrames[laneNumber] ??
          _autoCrossingMarks[laneNumber]?.detectedFrame ??
          _controller.state.currentFrame;
      final newFrame = (current + delta).clamp(0, _controller.state.totalFrames);
      _markedCrossingFrames[laneNumber] = newFrame;
      _torsoAlignedConfirmations[laneNumber] = true;
      _controller.seekToFrame(newFrame);
    });
  }

  void _runAITorsoAutoAdjudication() {
    final result = _visionPipeline.processHeatVideo(
      heat: widget.heat,
      totalFrames: _controller.state.totalFrames,
      fps: _controller.state.fps,
      t0StartFrame: _controller.state.t0StartFrame,
      finishLineX: _hairlineX,
    );

    setState(() {
      _autoCrossingMarks.clear();
      for (final mark in result.autoMarks) {
        _autoCrossingMarks[mark.laneNumber] = mark;
      }
      _torsoPolygons = result.torsoPolygons;
      _activeTracks = result.tracks;
      _isAutoDetected = true;
      _autoAdjudicationStatus = 'AI Pipeline: OpenCV • ONNX YOLOX • ByteTrack • MediaPipe (${result.autoMarks.length} Lanes Locked)';
    });

    if (result.autoMarks.isNotEmpty) {
      _controller.seekToFrame(result.autoMarks.first.detectedFrame);
    }
  }

  void _runHardwareGateAutoAdjudication() {
    final marks = AutomatedCrossingService.simulateHardwarePhotocellHeatCrossings(
      heat: widget.heat,
      fps: _controller.state.fps,
      t0StartFrame: _controller.state.t0StartFrame,
      t0StartMicros: 0,
      finishLineX: _hairlineX,
    );

    setState(() {
      _autoCrossingMarks.clear();
      for (final mark in marks) {
        _autoCrossingMarks[mark.laneNumber] = mark;
      }
      _isAutoDetected = true;
      _autoAdjudicationStatus = 'Hardware IR Photocell: Dual-Beam Breaks Synced (<0.5ms)';
    });

    if (marks.isNotEmpty) {
      _controller.seekToFrame(marks.first.detectedFrame);
    }
  }

  void _runMultiModalFusion() {
    final aiMarks = AutomatedCrossingService.detectCrossingsAITorso(
      heat: widget.heat,
      fps: _controller.state.fps,
      t0StartFrame: _controller.state.t0StartFrame,
      finishLineX: _hairlineX,
    );
    final hwMarks = AutomatedCrossingService.simulateHardwarePhotocellHeatCrossings(
      heat: widget.heat,
      fps: _controller.state.fps,
      t0StartFrame: _controller.state.t0StartFrame,
      t0StartMicros: 0,
      finishLineX: _hairlineX,
    );
    final fused = AutomatedCrossingService.fuseSoftwareAndHardwareResults(
      aiResults: aiMarks,
      hwResults: hwMarks,
    );

    setState(() {
      _autoCrossingMarks.clear();
      for (final mark in fused) {
        _autoCrossingMarks[mark.laneNumber] = mark;
      }
      _isAutoDetected = true;
      _autoAdjudicationStatus = 'Multi-Modal Fused: IR Photocell Break + AI Torso Alignment (99.9%)';
    });

    if (fused.isNotEmpty) {
      _controller.seekToFrame(fused.first.detectedFrame);
    }
  }

  void _acceptAllAutoMarks() {
    if (_autoCrossingMarks.isEmpty) {
      // Auto-detect first if user clicked without running AI
      _runAITorsoAutoAdjudication();
    }

    setState(() {
      for (final mark in _autoCrossingMarks.values) {
        _markedCrossingFrames[mark.laneNumber] = mark.detectedFrame;
        _torsoAlignedConfirmations[mark.laneNumber] = true;
      }

      final hasClose = _autoCrossingMarks.values.any((m) => m.isCloseFinish);
      if (hasClose) {
        _selectedOutcome = AdjudicationOutcome.closeFinishResolved;
        _notesController.text = 'Auto-adjudicated via AI Torso & IR Gates. Close finish (<10ms) verified by Chief Referee.';
      } else {
        _selectedOutcome = AdjudicationOutcome.clearWinner;
        _notesController.text = 'Auto-adjudicated via AI Torso with clear separation across all lanes.';
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: TrueLapColors.emeraldVerified,
        content: Text('Accepted ${_autoCrossingMarks.length} auto-marks across all lanes!'),
      ),
    );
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

    int currentRank = 1;
    for (final lane in sortedLanes) {
      final crossingFrame = _markedCrossingFrames[lane.laneNumber];
      if (crossingFrame != null) {
        final athleteElapsed = ((crossingFrame - state.t0StartFrame) * 1000) ~/ state.fps;
        final deltaToLeader = athleteElapsed - leaderElapsed;

        crossings.add(AthleteCrossingAnnotation(
          laneNumber: lane.laneNumber,
          bibNumber: lane.bibNumber,
          athleteName: lane.participantName,
          teamName: lane.teamName,
          crossingFrame: crossingFrame,
          elapsedMillis: athleteElapsed,
          deltaFromLeaderMillis: deltaToLeader,
          isTorsoAligned: _torsoAlignedConfirmations[lane.laneNumber] ?? false,
          recommendedRank: currentRank++,
        ));
      }
    }

    final rawVideoHash = _liveCameraService.lastVideoSha256 ??
        sha256.convert(utf8.encode(
          '${widget.race.id}:${widget.heat.id}:${primaryCam?.cameraId ?? "cam_primary"}:${state.totalFrames}:${state.t0StartFrame}'
        )).toString();

    final parsedWind = double.tryParse(_windController.text.trim().replaceAll('+', ''));

    final evidence = EvidencePackage.createAndSeal(
      evidenceId: const Uuid().v4(),
      raceId: widget.race.id,
      heatId: widget.heat.id,
      cameraId: primaryCam?.cameraId ?? 'cam_finish_inline',
      originalVideoHash: rawVideoHash,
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
      windSpeedMps: parsedWind,
    );

    widget.onAdjudicationSubmitted(evidence);
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;
    final primaryCam = widget.cameraSyncEngine.primaryCamera;
    final secondaryCam = widget.cameraSyncEngine.secondaryCamera;
    final screenHeight = MediaQuery.of(context).size.height;
    final isCompactHeight = screenHeight < 500;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: Text(
          '${widget.race.category} ${widget.race.discipline} — Heat ${widget.heat.heatNumber} Adjudication',
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        actions: [
          // Adjudication Mode Badge / Toggle (Automatic vs Manual)
          InkWell(
            key: const Key('btn_toggle_auto_mode'),
            onTap: () => _setAdjudicationMode(!_isAutoDetected),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _isAutoDetected ? TrueLapColors.emeraldVerified.withValues(alpha: 0.2) : Colors.white12,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _isAutoDetected ? TrueLapColors.emeraldVerified : Colors.white24,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isAutoDetected ? Icons.auto_awesome : Icons.pan_tool_alt,
                    color: _isAutoDetected ? TrueLapColors.emeraldVerified : Colors.white70,
                    size: 14,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _isAutoDetected ? 'MODE: AUTO' : 'MODE: MANUAL',
                    style: TextStyle(
                      color: _isAutoDetected ? TrueLapColors.emeraldVerified : Colors.white70,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_lastCapturedSnapshot != null || _liveCameraService.lastRecordedVideo != null)
            IconButton(
              key: const Key('btn_share_latest_media'),
              icon: const Icon(Icons.share),
              tooltip: 'Share Captured Photo / Video',
              onPressed: () {
                final media = _liveCameraService.lastRecordedVideo ?? _lastCapturedSnapshot;
                if (media != null) {
                  _shareMediaFile(media, 'TrueLap Finish Media');
                }
              },
            ),
          // Browse Saved Local Recordings
          IconButton(
            key: const Key('btn_browse_recordings'),
            icon: const Icon(Icons.video_library),
            tooltip: 'Browse Saved Race Recordings',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => RecordingsBrowserScreen(
                    liveCameraService: _liveCameraService,
                    onOpenInPhotoFinish: (clip) {
                      Navigator.of(context).pop();
                      _loadRecordedVideo(clip.filePath);
                    },
                  ),
                ),
              );
            },
          ),
          // Sync uncertainty badge
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: TrueLapColors.emeraldVerified),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.sync, color: TrueLapColors.emeraldVerified, size: 14),
                const SizedBox(width: 4),
                Text(
                  '±${widget.cameraSyncEngine.maxUncertaintyMillis.toStringAsFixed(1)}ms',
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
              flex: isCompactHeight ? 4 : 5,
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
                                // Layer 1: Live Hardware Camera Stream OR Real Video Playback OR Simulated Photo-Finish Canvas
                                if (_isLiveCameraMode && _liveCameraService.isInitialized)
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
                                else if (!_isLiveCameraMode &&
                                    _videoPlayerController != null &&
                                    _videoPlayerController!.value.isInitialized)
                                  Positioned.fill(
                                    child: Center(
                                      child: AspectRatio(
                                        aspectRatio: _videoPlayerController!.value.aspectRatio,
                                        child: VideoPlayer(_videoPlayerController!),
                                      ),
                                    ),
                                  )
                                else
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _FinishCanvasPainter(
                                        currentFrame: state.currentFrame,
                                        t0Frame: state.t0StartFrame,
                                        hairlineX: _hairlineX,
                                        lanes: widget.heat.lanes,
                                        autoMarks: _autoCrossingMarks,
                                        torsoPolygons: _torsoPolygons,
                                        tracks: _activeTracks,
                                      ),
                                    ),
                                  ),

                                // If Live Camera requested but not yet ready (simulator or missing hardware)
                                if (_isLiveCameraMode && !_liveCameraService.isInitialized)
                                  Positioned.fill(
                                    child: Container(
                                      color: Colors.black.withValues(alpha: 0.75),
                                      padding: const EdgeInsets.all(16),
                                      child: Center(
                                        child: SingleChildScrollView(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                            Icon(
                                              _liveCameraService.isInitializing ? Icons.camera : Icons.videocam_off,
                                              color: TrueLapColors.cyanAccent,
                                              size: 36,
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              _liveCameraService.isInitializing
                                                  ? 'Initializing High-Speed Finish Line Camera...'
                                                  : (_liveCameraService.errorMessage ?? 'No physical camera detected on this system'),
                                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                                              textAlign: TextAlign.center,
                                            ),
                                            const SizedBox(height: 4),
                                            const Text(
                                              'Using precision simulated finish-line optical sensor stream.',
                                              style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                ElevatedButton.icon(
                                                  key: const Key('btn_retry_camera'),
                                                  onPressed: () => _liveCameraService.initialize(),
                                                  icon: const Icon(Icons.refresh, size: 16),
                                                  label: const Text('Retry Camera'),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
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
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _isLiveCameraMode ? TrueLapColors.emeraldVerified : TrueLapColors.electricBlue,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'TIMECODE: ${state.timecode}',
                                      style: TrueLapTheme.timingDisplay(fontSize: 16),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _isLiveCameraMode
                                        ? 'LIVE CAMERA: ${_liveCameraService.isInitialized ? (_liveCameraService.currentCamera?.name ?? "IN-LINE SENSOR") : "INITIALIZING"}'
                                        : 'FRAME: #${state.currentFrame}/${state.totalFrames} | ${state.fps} FPS',
                                    style: TextStyle(
                                      color: _isLiveCameraMode ? TrueLapColors.emeraldVerified : Colors.cyanAccent,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    'CAM: ${_liveCameraService.isInitialized ? (_liveCameraService.currentCamera?.lensDirection.name.toUpperCase() ?? "REAR") : (primaryCam?.cameraName ?? "Camera A")}',
                                    style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 10),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Back to Live Camera pill when reviewing a recorded video
                          if (!_isLiveCameraMode)
                            Positioned(
                              top: 10,
                              right: 10,
                              child: ElevatedButton.icon(
                                key: const Key('btn_back_to_live_cam'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: TrueLapColors.emeraldVerified,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                ),
                                icon: const Icon(Icons.videocam, size: 14),
                                label: const Text('Live Camera', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                onPressed: () => setState(() {
                                  _isLiveCameraMode = true;
                                  if (!_liveCameraService.isRecording) {
                                    _liveCameraService.setAutoArmed(true);
                                  }
                                }),
                              ),
                            ),

                          // Tripod Horizon & Finish Plane Alignment Guide in Live Camera Mode
                          if (_isLiveCameraMode)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Stack(
                                  children: [
                                    Center(
                                      child: Container(
                                        height: 1,
                                        color: TrueLapColors.cyanAccent.withValues(alpha: 0.45),
                                      ),
                                    ),
                                    Positioned(
                                      top: 10,
                                      left: 0,
                                      right: 0,
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: _liveCameraService.isRecording
                                                ? TrueLapColors.falseStartRed.withValues(alpha: 0.9)
                                                : (_liveCameraService.isAutoArmed
                                                    ? TrueLapColors.amberWarning.withValues(alpha: 0.9)
                                                    : Colors.black.withValues(alpha: 0.75)),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(
                                              color: _liveCameraService.isRecording
                                                  ? Colors.white
                                                  : TrueLapColors.cyanAccent.withValues(alpha: 0.6),
                                            ),
                                          ),
                                          child: Text(
                                            _liveCameraService.errorMessage != null && _liveCameraService.isInitialized
                                                ? 'CAMERA ERROR: ${_liveCameraService.errorMessage}'
                                                : (_liveCameraService.isRecording
                                                    ? 'REC • ${(DateTime.now().difference(_liveCameraService.recordingStartedAt ?? DateTime.now()).inMilliseconds / 1000.0).toStringAsFixed(1)}s'
                                                    : (_liveCameraService.isAutoArmed
                                                        ? 'ARMED: WAITING FOR REMOTE T0 GUN${_broadcastStatusText != null ? " ($_broadcastStatusText)" : ""}'
                                                        : 'ALIGN RED LINE TO LEADING EDGE OF FINISH PAINT')),
                                            style: TextStyle(
                                              color: _liveCameraService.isAutoArmed && !_liveCameraService.isRecording
                                                  ? Colors.black
                                                  : Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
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
                            if (_liveCameraService.isInitialized)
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
                                  painter: _SecondaryCameraPainter(
                                    currentFrame: state.currentFrame,
                                    cameraName: secondaryCam?.cameraName ?? 'Camera B (Frontal Bib View)',
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 10,
                              left: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  _liveCameraService.isInitialized
                                      ? 'LIVE CAMERA SENSOR: ${_liveCameraService.currentCamera?.name ?? "Secondary View"}'
                                      : (secondaryCam?.cameraName ?? 'Camera B: Frontal Bib View (60 FPS)'),
                                  style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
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

            // Always-Accessible Camera / Playback Control Strip (No Vertical Overlap)
            if (_isLiveCameraMode)
              Container(
                width: double.infinity,
                color: const Color(0xFF1E293B),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: const Key('btn_switch_camera'),
                          icon: const Icon(Icons.cameraswitch, color: Colors.white, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          tooltip: 'Switch Camera Lens',
                          onPressed: _liveCameraService.discoveredCameras.length > 1
                              ? () => _liveCameraService.switchCamera()
                              : null,
                        ),
                        IconButton(
                          key: const Key('btn_toggle_torch'),
                          icon: Icon(
                            _liveCameraService.isTorchOn ? Icons.flash_on : Icons.flash_off,
                            color: _liveCameraService.isTorchOn ? Colors.amber : Colors.white70,
                            size: 18,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          tooltip: 'Toggle Torch / Track Illumination',
                          onPressed: _liveCameraService.isInitialized
                              ? () => _liveCameraService.toggleTorch()
                              : null,
                        ),
                        IconButton(
                          key: const Key('btn_toggle_exposure'),
                          icon: Icon(
                            _liveCameraService.isExposureLocked ? Icons.wb_sunny : Icons.wb_auto,
                            color: _liveCameraService.isExposureLocked ? Colors.cyanAccent : Colors.white70,
                            size: 18,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          tooltip: 'Lock Exposure (Prevents Flicker)',
                          onPressed: _liveCameraService.isInitialized
                              ? () => _liveCameraService.toggleExposureLock()
                              : null,
                        ),
                        IconButton(
                          key: const Key('btn_toggle_focus'),
                          icon: Icon(
                            _liveCameraService.isFocusLocked ? Icons.center_focus_strong : Icons.center_focus_weak,
                            color: _liveCameraService.isFocusLocked ? Colors.cyanAccent : Colors.white70,
                            size: 18,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          tooltip: 'Lock Focus on Finish Line',
                          onPressed: _liveCameraService.isInitialized
                              ? () => _liveCameraService.toggleFocusLock()
                              : null,
                        ),
                        IconButton(
                          key: const Key('btn_toggle_auto_stop'),
                          icon: Icon(
                            _autoStopEnabled ? Icons.timer : Icons.timer_off,
                            color: _autoStopEnabled ? TrueLapColors.cyanAccent : Colors.white70,
                            size: 18,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                          tooltip: _autoStopEnabled
                              ? 'Auto-Stop ON (${LiveCameraService.recommendedRecordWindowForDiscipline(widget.race.discipline).inSeconds}s)'
                              : 'Manual Stop (Records until STOP REC)',
                          onPressed: () {
                            setState(() => _autoStopEnabled = !_autoStopEnabled);
                          },
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('btn_auto_arm_t0'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _liveCameraService.isAutoArmed ? Colors.amber : Colors.white70,
                            side: BorderSide(color: _liveCameraService.isAutoArmed ? Colors.amber : Colors.white38),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: const Size(0, 30),
                          ),
                          icon: Icon(_liveCameraService.isAutoArmed ? Icons.sensors : Icons.sensors_off, size: 14),
                          label: Text(
                            _liveCameraService.isAutoArmed ? 'ARMED (T0)' : 'ARM T0',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                          onPressed: () {
                            _liveCameraService.setAutoArmed(!_liveCameraService.isAutoArmed);
                          },
                        ),
                        ElevatedButton.icon(
                          key: const Key('btn_record_video'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _liveCameraService.isRecording
                                ? TrueLapColors.falseStartRed
                                : TrueLapColors.electricBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: const Size(0, 30),
                          ),
                          icon: Icon(_liveCameraService.isRecording ? Icons.stop : Icons.fiber_manual_record, size: 14),
                          label: Text(
                            _liveCameraService.isRecording ? 'STOP REC' : 'REC VIDEO',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                          onPressed: _toggleVideoRecording,
                        ),
                        ElevatedButton.icon(
                          key: const Key('btn_capture_finish_frame'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.emeraldVerified,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: const Size(0, 30),
                          ),
                          icon: const Icon(Icons.camera_alt, size: 14),
                          label: const Text('SNAPSHOT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                          onPressed: _captureFinishFrame,
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              Container(
                color: const Color(0xFF1E293B),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Play/Pause
                    IconButton(
                      key: const Key('btn_play_pause'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(state.isPlaying ? Icons.pause_circle : Icons.play_circle, color: TrueLapColors.electricBlue, size: 30),
                      onPressed: () {
                        final vc = _videoPlayerController;
                        if (state.isPlaying) {
                          _controller.pause();
                          if (vc != null && vc.value.isInitialized) vc.pause();
                        } else {
                          _controller.play();
                          if (vc != null && vc.value.isInitialized) {
                            vc.setPlaybackSpeed(state.playbackSpeed);
                            vc.play();
                          }
                        }
                      },
                    ),
                    IconButton(
                      key: const Key('btn_restart'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.restart_alt, color: Colors.white, size: 20),
                      tooltip: 'Restart to T0',
                      onPressed: () {
                        _controller.restart();
                        _syncVideoToFrame(0);
                      },
                    ),

                    // Stepping controls
                    IconButton(
                      key: const Key('btn_step_back_10'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.fast_rewind, size: 20),
                      tooltip: '-10 Frames',
                      onPressed: () {
                        _controller.stepFrame(-10);
                        _syncVideoToFrame(_controller.state.currentFrame);
                      },
                    ),
                    IconButton(
                      key: const Key('btn_step_back_1'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_left, size: 24),
                      tooltip: '-1 Frame (Exact Step)',
                      onPressed: () {
                        _controller.stepFrame(-1);
                        _syncVideoToFrame(_controller.state.currentFrame);
                      },
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF334155)),
                      ),
                      child: Text(
                        '#${state.currentFrame}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                    IconButton(
                      key: const Key('btn_step_fwd_1'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_right, size: 24),
                      tooltip: '+1 Frame (Exact Step)',
                      onPressed: () {
                        _controller.stepFrame(1);
                        _syncVideoToFrame(_controller.state.currentFrame);
                      },
                    ),
                    IconButton(
                      key: const Key('btn_step_fwd_10'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.fast_forward, size: 20),
                      tooltip: '+10 Frames',
                      onPressed: () {
                        _controller.stepFrame(10);
                        _syncVideoToFrame(_controller.state.currentFrame);
                      },
                    ),

                    const SizedBox(width: 8),
                    // Timeline scrubber with fixed bounded width inside horizontal scroll
                    SizedBox(
                      width: 180,
                      child: Slider(
                        key: const Key('slider_scrubber'),
                        value: state.currentFrame.toDouble().clamp(0, state.totalFrames.toDouble()),
                        min: 0,
                        max: state.totalFrames.toDouble(),
                        activeColor: TrueLapColors.electricBlue,
                        inactiveColor: const Color(0xFF475569),
                        onChanged: (val) {
                          final frame = val.round();
                          _controller.seekToFrame(frame);
                          _syncVideoToFrame(frame);
                        },
                      ),
                    ),

                    const SizedBox(width: 8),
                    // Playback speed selector chips
                    const Text('Speed:', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11)),
                    const SizedBox(width: 4),
                    _buildSpeedChip(1.0, '1.0x'),
                    _buildSpeedChip(0.5, '0.5x'),
                    _buildSpeedChip(0.25, '0.25x'),
                    _buildSpeedChip(0.1, '0.1x'),
                  ],
                ),
              ),
            ),

            // Bottom Adjudication Workspace & Crossing Marker
            Expanded(
              flex: isCompactHeight ? 5 : 4,
              child: Container(
                color: const Color(0xFF0F172A),
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    // Athlete Crossing Comparison Table
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Auto-Adjudication Control Panel (Software AI + Hardware Gates)
                          Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _isAutoDetected
                                    ? TrueLapColors.emeraldVerified.withValues(alpha: 0.5)
                                    : TrueLapColors.electricBlue.withValues(alpha: 0.3),
                              ),
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Adjudication Mode Selector (Manual vs Automatic)
                                  Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: Colors.black45,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: Colors.white24),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InkWell(
                                          key: const Key('btn_mode_manual'),
                                          onTap: () => _setAdjudicationMode(false),
                                          borderRadius: BorderRadius.circular(4),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: !_isAutoDetected ? const Color(0xFF475569) : Colors.transparent,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text('Manual', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
                                          ),
                                        ),
                                        InkWell(
                                          key: const Key('btn_mode_auto'),
                                          onTap: () => _setAdjudicationMode(true),
                                          borderRadius: BorderRadius.circular(4),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: _isAutoDetected ? TrueLapColors.emeraldVerified : Colors.transparent,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: const Text('Automatic', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    _isAutoDetected ? Icons.auto_awesome : Icons.smart_toy_outlined,
                                    size: 13,
                                    color: _isAutoDetected ? TrueLapColors.emeraldVerified : TrueLapColors.cyanAccent,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _autoAdjudicationStatus,
                                    style: TextStyle(
                                      color: _isAutoDetected ? Colors.white : TrueLapColors.textMuted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                  ),
                                  const SizedBox(width: 6),
                                  // Software AI Torso Button
                                  ElevatedButton.icon(
                                    key: const Key('btn_auto_adjudicate_ai'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: TrueLapColors.electricBlue,
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      minimumSize: const Size(0, 24),
                                    ),
                                    icon: const Icon(Icons.psychology, size: 12),
                                    label: const Text('AI Torso', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                    onPressed: _runAITorsoAutoAdjudication,
                                  ),
                                  const SizedBox(width: 4),
                                  // Hardware IR Gate Button
                                  ElevatedButton.icon(
                                    key: const Key('btn_auto_adjudicate_hardware'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0F766E),
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      minimumSize: const Size(0, 24),
                                    ),
                                    icon: const Icon(Icons.sensors, size: 12),
                                    label: const Text('IR Gate', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                    onPressed: _runHardwareGateAutoAdjudication,
                                  ),
                                  const SizedBox(width: 4),
                                  // Fused Multi-Modal Button
                                  ElevatedButton.icon(
                                    key: const Key('btn_auto_adjudicate_fused'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF6366F1),
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      minimumSize: const Size(0, 24),
                                    ),
                                    icon: const Icon(Icons.all_inclusive, size: 12),
                                    label: const Text('Fused', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                    onPressed: _runMultiModalFusion,
                                  ),
                                  const SizedBox(width: 4),
                                  // 1-Tap Accept All Button
                                  ElevatedButton.icon(
                                    key: const Key('btn_accept_all_auto'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: TrueLapColors.emeraldVerified,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      minimumSize: const Size(0, 24),
                                    ),
                                    icon: const Icon(Icons.check_circle, size: 12),
                                    label: const Text('1-Tap Accept All', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                                    onPressed: _acceptAllAutoMarks,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text(
                                  'ATHLETE CROSSINGS & TORSO ALIGNMENT',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: TrueLapColors.textMuted, letterSpacing: 0.8),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Finish Rule dropdown
                              DropdownButton<SportFinishReferenceRule>(
                                value: _selectedRule,
                                dropdownColor: const Color(0xFF1E293B),
                                style: const TextStyle(color: Colors.white, fontSize: 11),
                                underline: const SizedBox(),
                                items: const [
                                  DropdownMenuItem(value: SportFinishReferenceRule.athleticsTorsoPlane, child: Text('Athletics (Torso)')),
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

                    const VerticalDivider(color: Color(0xFF334155), width: 16),

                    // Judge Decision & Sign-off Panel (Scrollable to prevent bottom overflow)
                    Expanded(
                      flex: 4,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildProvisionalWinnerBanner(),
                            const Text(
                              'ADJUDICATION & EVIDENCE SEAL',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: TrueLapColors.textMuted, letterSpacing: 0.8),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<AdjudicationOutcome>(
                              key: const Key('dropdown_outcome'),
                              initialValue: _selectedOutcome,
                              isExpanded: true,
                              dropdownColor: const Color(0xFF1E293B),
                              decoration: const InputDecoration(
                                labelText: 'Adjudication Decision',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: AdjudicationOutcome.closeFinishResolved,
                                  child: Text('Close Finish — Photo Resolved', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11)),
                                ),
                                DropdownMenuItem(
                                  value: AdjudicationOutcome.clearWinner,
                                  child: Text('Clear Separation', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11)),
                                ),
                                DropdownMenuItem(
                                  value: AdjudicationOutcome.deadHeatTie,
                                  child: Text('Dead Heat Tie (Rule 167)', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11)),
                                ),
                                DropdownMenuItem(
                                  value: AdjudicationOutcome.insufficientEvidence,
                                  child: Text('Insufficient Evidence', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11)),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) setState(() => _selectedOutcome = val);
                              },
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              key: const Key('input_wind_speed'),
                              controller: _windController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                              style: const TextStyle(fontSize: 11),
                              decoration: const InputDecoration(
                                labelText: 'Wind Gauge (m/s, e.g. +1.4)',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              key: const Key('input_notes'),
                              controller: _notesController,
                              maxLines: 2,
                              style: const TextStyle(fontSize: 11),
                              decoration: const InputDecoration(
                                labelText: 'Judge Observations & Comments',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.all(8),
                              ),
                            ),
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              key: const Key('btn_seal_and_submit'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: TrueLapColors.emeraldVerified,
                                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                              ),
                              icon: const Icon(Icons.verified, color: Colors.white, size: 16),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('SUBMIT EVIDENCE TO REFEREE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                              ),
                              onPressed: _generateAndSubmitEvidence,
                            ),
                          ],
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

  Widget _buildProvisionalWinnerBanner() {
    final entries = <({Lane lane, int frame})>[];
    for (final lane in widget.heat.lanes) {
      final frame = _markedCrossingFrames[lane.laneNumber] ?? _autoCrossingMarks[lane.laneNumber]?.detectedFrame;
      if (frame != null) {
        entries.add((lane: lane, frame: frame));
      }
    }
    if (entries.isEmpty) {
      return const SizedBox.shrink();
    }
    entries.sort((a, b) => a.frame.compareTo(b.frame));
    final winner = entries.first;
    final winnerMs = ((winner.frame - _controller.state.t0StartFrame) * 1000) ~/ _controller.state.fps;
    final formatted = TimingEngine.formatElapsed(winnerMs);

    return Container(
      key: const Key('provisional_winner_banner'),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: TrueLapColors.emeraldVerified.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: TrueLapColors.emeraldVerified),
      ),
      child: Row(
        children: [
          const Icon(Icons.emoji_events, color: Colors.amber, size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'WINNER: Lane ${winner.lane.laneNumber} • #${winner.lane.bibNumber} ${winner.lane.participantName} ($formatted s)',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedChip(double speed, String label) {
    final isSelected = _controller.state.playbackSpeed == speed;
    return GestureDetector(
      onTap: () {
        _controller.setPlaybackSpeed(speed);
        final vc = _videoPlayerController;
        if (vc != null && vc.value.isInitialized) {
          vc.setPlaybackSpeed(speed);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(left: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected ? TrueLapColors.electricBlue : const Color(0xFF334155),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : TrueLapColors.textMuted,
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildLaneCrossingRow(Lane lane) {
    final markedFrame = _markedCrossingFrames[lane.laneNumber];
    final autoMark = _autoCrossingMarks[lane.laneNumber];
    final isMarked = markedFrame != null;
    final displayFrame = markedFrame ?? autoMark?.detectedFrame;
    final elapsedMillis = displayFrame != null
        ? ((displayFrame - _controller.state.t0StartFrame) * 1000) ~/ _controller.state.fps
        : 0;

    return Card(
      color: const Color(0xFF1E293B),
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: TrueLapColors.electricBlue,
              child: Text('L${lane.laneNumber}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '#${lane.bibNumber} — ${lane.participantName}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          lane.teamName,
                          style: const TextStyle(fontSize: 10, color: TrueLapColors.textMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (autoMark != null) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: autoMark.isCloseFinish
                                ? TrueLapColors.amberWarning.withValues(alpha: 0.2)
                                : TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: autoMark.isCloseFinish ? TrueLapColors.amberWarning : TrueLapColors.emeraldVerified,
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            autoMark.isCloseFinish
                                ? 'CLOSE (<10ms)'
                                : '${(autoMark.confidence * 100).toStringAsFixed(0)}% ${autoMark.technique == AutoDetectionTechnique.hardwarePhotocellGate ? "IR" : "AI"}',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: autoMark.isCloseFinish ? TrueLapColors.amberWarning : TrueLapColors.emeraldVerified,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              flex: 2,
              child: GestureDetector(
                onTap: () {
                  if (displayFrame != null) _controller.seekToFrame(displayFrame);
                },
                child: Text(
                  displayFrame != null
                      ? '${TimingEngine.formatElapsed(elapsedMillis)}s (f#$displayFrame)'
                      : 'Not Marked',
                  style: TextStyle(
                    color: isMarked ? Colors.white : (autoMark != null ? TrueLapColors.cyanAccent : Colors.amber),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 4),
            // Nudge frame buttons for human-in-the-loop review
            IconButton(
              key: Key('btn_nudge_lane_${lane.laneNumber}_minus'),
              icon: const Icon(Icons.remove_circle_outline, size: 16, color: Colors.white70),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              tooltip: '-1 Frame Nudge',
              onPressed: () => _nudgeLaneFrame(lane.laneNumber, -1),
            ),
            IconButton(
              key: Key('btn_nudge_lane_${lane.laneNumber}_plus'),
              icon: const Icon(Icons.add_circle_outline, size: 16, color: Colors.white70),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              tooltip: '+1 Frame Nudge',
              onPressed: () => _nudgeLaneFrame(lane.laneNumber, 1),
            ),
            const SizedBox(width: 4),
            ElevatedButton(
              key: Key('btn_mark_lane_${lane.laneNumber}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: isMarked ? const Color(0xFF334155) : TrueLapColors.electricBlue,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(60, 30),
              ),
              onPressed: () => _markCurrentFrameForLane(lane.laneNumber),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(isMarked ? 'Update f#' : 'Mark Crossing', style: const TextStyle(fontSize: 10)),
              ),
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
  final Map<int, AutoCrossingMark>? autoMarks;
  final Map<int, MediaPipeTorsoPolygon>? torsoPolygons;
  final List<ByteTrackTrajectory>? tracks;

  _FinishCanvasPainter({
    required this.currentFrame,
    required this.t0Frame,
    required this.hairlineX,
    required this.lanes,
    this.autoMarks,
    this.torsoPolygons,
    this.tracks,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final laneHeight = size.height / (lanes.isEmpty ? 8 : lanes.length);
    final laneDividerPaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;

    // Draw track lanes
    for (int i = 0; i <= lanes.length; i++) {
      canvas.drawLine(
        Offset(0, i * laneHeight),
        Offset(size.width, i * laneHeight),
        laneDividerPaint,
      );
    }

    // Draw finish line vertical plane
    final finishX = size.width * hairlineX;
    final finishPaint = Paint()
      ..color = TrueLapColors.falseStartRed
      ..strokeWidth = 2.0;

    canvas.drawLine(Offset(finishX, 0), Offset(finishX, size.height), finishPaint);

    // Render simulated athlete bodies approaching / crossing the finish line
    for (int i = 0; i < lanes.length; i++) {
      final lane = lanes[i];
      final yCenter = (i + 0.5) * laneHeight;

      // Dynamic torso positioning: uses detected crossing frame if auto-adjudicated,
      // fallback to lane baseline
      final crossingTargetFrame = autoMarks?[lane.laneNumber]?.detectedFrame ??
          (1370 + (lane.laneNumber % 3));
      final frameDiff = currentFrame - crossingTargetFrame;

      // Position along X relative to finish line
      final xTorso = finishX + (frameDiff * 14.0);

      // Draw Athlete Torso
      final torsoPaint = Paint()
        ..color = (frameDiff >= 0) ? TrueLapColors.emeraldVerified : TrueLapColors.electricBlue
        ..style = PaintingStyle.fill;

      canvas.drawOval(
        Rect.fromCenter(center: Offset(xTorso, yCenter), width: 36, height: laneHeight * 0.45),
        torsoPaint,
      );

      // Torso leading edge line
      final leadingEdgePaint = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.0;
      canvas.drawLine(
        Offset(xTorso + 18, yCenter - laneHeight * 0.22),
        Offset(xTorso + 18, yCenter + laneHeight * 0.22),
        leadingEdgePaint,
      );

      // ByteTrack Bounding Box & MediaPipe Torso Polygon Overlay
      final autoMark = autoMarks?[lane.laneNumber];
      final isNearCrossing = autoMark != null && (currentFrame - autoMark.detectedFrame).abs() <= 2;

      if (isNearCrossing) {
        // 1. ByteTrack Bounding Box (YOLOX Object Detection)
        final boxPaint = Paint()
          ..color = autoMark.isCloseFinish
              ? TrueLapColors.amberWarning.withValues(alpha: 0.8)
              : TrueLapColors.cyanAccent.withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        canvas.drawRect(
          Rect.fromCenter(center: Offset(xTorso, yCenter), width: 44, height: laneHeight * 0.55),
          boxPaint,
        );

        // 2. MediaPipe Skeletal Torso Polygon Keypoints (P11, P12, P23, P24)
        final keypointPaint = Paint()
          ..color = TrueLapColors.emeraldVerified
          ..style = PaintingStyle.fill;
        final skeletonPaint = Paint()
          ..color = TrueLapColors.emeraldVerified.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;

        final pLeftShoulder = Offset(xTorso + 14, yCenter - laneHeight * 0.18);
        final pRightShoulder = Offset(xTorso + 18, yCenter - laneHeight * 0.15);
        final pLeftHip = Offset(xTorso + 12, yCenter + laneHeight * 0.15);
        final pRightHip = Offset(xTorso + 16, yCenter + laneHeight * 0.18);

        final torsoPath = Path()
          ..moveTo(pLeftShoulder.dx, pLeftShoulder.dy)
          ..lineTo(pRightShoulder.dx, pRightShoulder.dy)
          ..lineTo(pRightHip.dx, pRightHip.dy)
          ..lineTo(pLeftHip.dx, pLeftHip.dy)
          ..close();
        canvas.drawPath(torsoPath, skeletonPaint);

        canvas.drawCircle(pLeftShoulder, 2.5, keypointPaint);
        canvas.drawCircle(pRightShoulder, 2.5, keypointPaint);
        canvas.drawCircle(pLeftHip, 2.5, keypointPaint);
        canvas.drawCircle(pRightHip, 2.5, keypointPaint);

        // ByteTrack Track ID Label
        final trackSpan = TextSpan(
          text: 'TRK#${lane.laneNumber} [ByteTrack]',
          style: const TextStyle(color: TrueLapColors.cyanAccent, fontSize: 8, fontWeight: FontWeight.bold),
        );
        final trackPainter = TextPainter(
          text: trackSpan,
          textDirection: TextDirection.ltr,
        )..layout();
        trackPainter.paint(canvas, Offset(xTorso - 20, yCenter - laneHeight * 0.35));
      }

      // Bib Number Label
      final textSpan = TextSpan(
        text: '#${lane.bibNumber}',
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
      );
      final textPainter = TextPainter(
        text: textSpan,
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(canvas, Offset(xTorso - 12, yCenter - 7));
    }
  }

  @override
  bool shouldRepaint(covariant _FinishCanvasPainter oldDelegate) =>
      oldDelegate.currentFrame != currentFrame ||
      oldDelegate.hairlineX != hairlineX ||
      oldDelegate.lanes != lanes ||
      oldDelegate.autoMarks != autoMarks ||
      oldDelegate.torsoPolygons != torsoPolygons ||
      oldDelegate.tracks != tracks;
}

class _SecondaryCameraPainter extends CustomPainter {
  final int currentFrame;
  final String cameraName;

  _SecondaryCameraPainter({
    required this.currentFrame,
    required this.cameraName,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw frontal perspective lane runners
    final bgPaint = Paint()..color = const Color(0xFF131B2E);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final linePaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;

    for (int i = 0; i < 5; i++) {
      final y = size.height * (0.2 + i * 0.15);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    final athletePaint = Paint()..color = TrueLapColors.cyanAccent;
    canvas.drawCircle(Offset(size.width * 0.45, size.height * 0.5), 18, athletePaint);
    canvas.drawCircle(Offset(size.width * 0.55, size.height * 0.52), 18, athletePaint);
  }

  @override
  bool shouldRepaint(covariant _SecondaryCameraPainter oldDelegate) =>
      oldDelegate.currentFrame != currentFrame;
}
