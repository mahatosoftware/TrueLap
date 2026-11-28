import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';

class DisplayOperatorController extends ChangeNotifier {
  final FirestoreService _firestoreService;
  final DisplaySession? _activeSession;

  Event? _activeEvent;
  Race? _activeRace;
  Heat? _activeHeat;
  DisplayScreenMode _screenMode = DisplayScreenMode.heatResults;
  bool _autoRotate = false;
  int _rotationIntervalSeconds = 10;
  Timer? _rotationTimer;

  final List<DisplayScreenMode> _rotationPlaylist = [
    DisplayScreenMode.heatResults,
    DisplayScreenMode.finalists,
    DisplayScreenMode.teamLeaderboard,
    DisplayScreenMode.upcomingRace,
  ];
  int _playlistIndex = 0;

  DisplayOperatorController({
    required FirestoreService firestore,
    Event? initialEvent,
    DisplaySession? initialSession,
  })  : _firestoreService = firestore,
        _activeSession = initialSession,
        _activeEvent = initialEvent {
    if (initialSession != null) {
      _screenMode = initialSession.activeScreenMode;
      _autoRotate = initialSession.autoRotate;
      _rotationIntervalSeconds = initialSession.rotationIntervalSeconds;
    }
  }

  Event? get activeEvent => _activeEvent;
  Race? get activeRace => _activeRace;
  Heat? get activeHeat => _activeHeat;
  DisplaySession? get activeSession => _activeSession;
  DisplayScreenMode get screenMode => _screenMode;
  bool get autoRotate => _autoRotate;
  int get rotationIntervalSeconds => _rotationIntervalSeconds;

  void setActiveEvent(Event event) {
    _activeEvent = event;
    notifyListeners();
  }

  void setActiveRace(Race race) {
    _activeRace = race;
    notifyListeners();
  }

  void setActiveHeat(Heat heat) {
    _activeHeat = heat;
    notifyListeners();
  }

  Future<void> setScreenMode(DisplayScreenMode mode) async {
    _screenMode = mode;
    notifyListeners();
    await _syncSessionToRemote();
  }

  void toggleAutoRotate(bool enabled) {
    _autoRotate = enabled;
    if (_autoRotate) {
      _startRotationTimer();
    } else {
      _rotationTimer?.cancel();
      _rotationTimer = null;
    }
    notifyListeners();
    _syncSessionToRemote();
  }

  void setRotationInterval(int seconds) {
    _rotationIntervalSeconds = seconds.clamp(3, 60);
    if (_autoRotate) {
      _startRotationTimer();
    }
    notifyListeners();
    _syncSessionToRemote();
  }

  void _startRotationTimer() {
    _rotationTimer?.cancel();
    _rotationTimer = Timer.periodic(Duration(seconds: _rotationIntervalSeconds), (_) {
      _playlistIndex = (_playlistIndex + 1) % _rotationPlaylist.length;
      _screenMode = _rotationPlaylist[_playlistIndex];
      notifyListeners();
      _syncSessionToRemote();
    });
  }

  Future<void> _syncSessionToRemote() async {
    final event = _activeEvent;
    final session = _activeSession;
    if (event == null || session == null) return;

    await _firestoreService.updateDisplaySessionScreenMode(
      eventId: event.id,
      sessionId: session.id,
      screenMode: _screenMode,
      currentRaceId: _activeRace?.id,
      currentHeatId: _activeHeat?.id,
    );
  }

  @override
  void dispose() {
    _rotationTimer?.cancel();
    super.dispose();
  }
}
