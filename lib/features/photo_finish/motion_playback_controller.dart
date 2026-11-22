import 'dart:async';
import 'package:flutter/material.dart';
import 'package:truelap/features/timing/timing_engine.dart';

class MotionPlaybackState {
  final int currentFrame;
  final int totalFrames;
  final int fps;
  final bool isPlaying;
  final double playbackSpeed; // 1.0, 0.5, 0.25, 0.1
  final double zoom;
  final Offset panOffset;
  final int t0StartFrame;
  final int finishEstimateFrame;
  final String cameraId;
  final String raceId;
  final bool isFullScreen;

  const MotionPlaybackState({
    required this.currentFrame,
    required this.totalFrames,
    required this.fps,
    this.isPlaying = false,
    this.playbackSpeed = 1.0,
    this.zoom = 1.0,
    this.panOffset = Offset.zero,
    required this.t0StartFrame,
    required this.finishEstimateFrame,
    required this.cameraId,
    required this.raceId,
    this.isFullScreen = false,
  });

  int get elapsedMillisFromT0 {
    final frameDelta = currentFrame - t0StartFrame;
    if (frameDelta < 0) return 0;
    return (frameDelta * 1000) ~/ fps;
  }

  String get timecode => TimingEngine.formatElapsed(elapsedMillisFromT0);

  MotionPlaybackState copyWith({
    int? currentFrame,
    int? totalFrames,
    int? fps,
    bool? isPlaying,
    double? playbackSpeed,
    double? zoom,
    Offset? panOffset,
    int? t0StartFrame,
    int? finishEstimateFrame,
    String? cameraId,
    String? raceId,
    bool? isFullScreen,
  }) {
    return MotionPlaybackState(
      currentFrame: currentFrame ?? this.currentFrame,
      totalFrames: totalFrames ?? this.totalFrames,
      fps: fps ?? this.fps,
      isPlaying: isPlaying ?? this.isPlaying,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      zoom: zoom ?? this.zoom,
      panOffset: panOffset ?? this.panOffset,
      t0StartFrame: t0StartFrame ?? this.t0StartFrame,
      finishEstimateFrame: finishEstimateFrame ?? this.finishEstimateFrame,
      cameraId: cameraId ?? this.cameraId,
      raceId: raceId ?? this.raceId,
      isFullScreen: isFullScreen ?? this.isFullScreen,
    );
  }
}

class MotionPlaybackController extends ChangeNotifier {
  MotionPlaybackState _state;
  Timer? _playbackTicker;

  MotionPlaybackController({
    required int totalFrames,
    required int fps,
    required int t0StartFrame,
    required int finishEstimateFrame,
    required String cameraId,
    required String raceId,
    int initialFrame = 0,
  }) : _state = MotionPlaybackState(
          currentFrame: initialFrame,
          totalFrames: totalFrames,
          fps: fps,
          t0StartFrame: t0StartFrame,
          finishEstimateFrame: finishEstimateFrame,
          cameraId: cameraId,
          raceId: raceId,
        );

  MotionPlaybackState get state => _state;

  void play() {
    if (_state.isPlaying) return;
    _state = _state.copyWith(isPlaying: true);
    notifyListeners();
    _startTicker();
  }

  void pause() {
    _playbackTicker?.cancel();
    _playbackTicker = null;
    if (_state.isPlaying) {
      _state = _state.copyWith(isPlaying: false);
      notifyListeners();
    }
  }

  void restart() {
    seekToFrame(_state.t0StartFrame);
  }

  void setPlaybackSpeed(double speed) {
    if (speed <= 0) return;
    _state = _state.copyWith(playbackSpeed: speed);
    notifyListeners();
    if (_state.isPlaying) {
      _startTicker(); // Restart ticker with updated interval
    }
  }

  void stepFrame(int delta) {
    pause();
    final nextFrame = (_state.currentFrame + delta).clamp(0, _state.totalFrames);
    _state = _state.copyWith(currentFrame: nextFrame);
    notifyListeners();
  }

  void seekToFrame(int frame) {
    final target = frame.clamp(0, _state.totalFrames);
    _state = _state.copyWith(currentFrame: target);
    notifyListeners();
  }

  void seekToFraction(double fraction) {
    final target = (fraction * _state.totalFrames).round();
    seekToFrame(target);
  }

  void setZoom(double zoom) {
    final clampedZoom = zoom.clamp(1.0, 5.0);
    _state = _state.copyWith(zoom: clampedZoom);
    notifyListeners();
  }

  void setPanOffset(Offset offset) {
    _state = _state.copyWith(panOffset: offset);
    notifyListeners();
  }

  void toggleFullScreen() {
    _state = _state.copyWith(isFullScreen: !_state.isFullScreen);
    notifyListeners();
  }

  void _startTicker() {
    _playbackTicker?.cancel();
    // Base frame interval in ms = 1000 / fps
    // At 120fps -> 8.33ms. At 0.1x speed -> 83.33ms per frame
    final intervalMs = (1000 / (_state.fps * _state.playbackSpeed)).round();
    _playbackTicker = Timer.periodic(Duration(milliseconds: intervalMs.clamp(5, 1000)), (_) {
      if (_state.currentFrame >= _state.totalFrames) {
        pause();
      } else {
        _state = _state.copyWith(currentFrame: _state.currentFrame + 1);
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _playbackTicker?.cancel();
    super.dispose();
  }
}
