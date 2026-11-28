import 'dart:async';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:truelap/core/auth/membership_repository.dart';
import 'package:truelap/core/auth/tournament_rbac_models.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/device_registration_service.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/services/tournament_rbac_service.dart';
import 'package:truelap/core/sync/device_session_registry.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/auth/auth_dialog.dart';
import 'package:truelap/features/auth/login_screen.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/camera_evidence/recordings_browser_screen.dart';
import 'package:truelap/features/devices/device_hub_screen.dart';
import 'package:truelap/features/devices/qr_scanner_dialog.dart';
import 'package:truelap/features/events/event_setup_wizard_screen.dart';
import 'package:truelap/features/events/tournament_members_screen.dart';
import 'package:truelap/features/events/tournament_setup_wizard_screen.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/manual/operator_manual_screen.dart';
import 'package:truelap/features/navigation/truelap_navigation_drawer.dart';
import 'package:truelap/features/organization/members_and_access_screen.dart';
import 'package:truelap/features/photo_finish/finish_line_workspace_screen.dart';
import 'package:truelap/features/race_control/unified_race_control_views.dart';
import 'package:truelap/features/reports/certificate_generator.dart';
import 'package:truelap/features/scoreboard/scoreboard_tv_screen.dart';
import 'package:truelap/features/starter/starter_screen.dart';
import 'package:truelap/features/timing/timing_engine.dart';

class TrueLapApp extends StatefulWidget {
  final FirebaseAuthService? authService;
  final bool initialUserAuthenticated;
  final Event? initialEvent;
  final Race? initialRace;
  final List<Race>? initialRaces;
  final Heat? initialHeat;
  final List<RankedAthlete>? initialRankings;
  final List<Participant>? initialParticipants;

  const TrueLapApp({
    super.key,
    this.authService,
    this.initialUserAuthenticated = false,
    this.initialEvent,
    this.initialRace,
    this.initialRaces,
    this.initialHeat,
    this.initialRankings,
    this.initialParticipants,
  });

  @override
  State<TrueLapApp> createState() => _TrueLapAppState();
}

class _TrueLapAppState extends State<TrueLapApp> {
  ThemeMode _themeMode = ThemeMode.dark;

  void _toggleThemeMode(ThemeMode mode) {
    setState(() => _themeMode = mode);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TrueLap',
      debugShowCheckedModeBanner: false,
      theme: TrueLapTheme.lightTheme,
      darkTheme: TrueLapTheme.darkTheme,
      themeMode: _themeMode,
      home: AuthGate(
        authService: widget.authService,
        initialUserAuthenticated: widget.initialUserAuthenticated,
        initialEvent: widget.initialEvent,
        initialRace: widget.initialRace,
        initialRaces: widget.initialRaces,
        initialHeat: widget.initialHeat,
        initialRankings: widget.initialRankings,
        initialParticipants: widget.initialParticipants,
        themeMode: _themeMode,
        onThemeModeChanged: _toggleThemeMode,
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  final FirebaseAuthService? authService;
  final bool initialUserAuthenticated;
  final Event? initialEvent;
  final Race? initialRace;
  final List<Race>? initialRaces;
  final Heat? initialHeat;
  final List<RankedAthlete>? initialRankings;
  final List<Participant>? initialParticipants;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  const AuthGate({
    super.key,
    this.authService,
    this.initialUserAuthenticated = false,
    this.initialEvent,
    this.initialRace,
    this.initialRaces,
    this.initialHeat,
    this.initialRankings,
    this.initialParticipants,
    this.themeMode = ThemeMode.dark,
    this.onThemeModeChanged,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final FirebaseAuthService _authService;
  bool _mockAuthenticated = false;
  StreamSubscription<dynamic>? _sub;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? FirebaseAuthService();
    _mockAuthenticated = widget.initialUserAuthenticated;

    _sub = _authService.authStateChanges.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  bool get _isAuthenticated {
    if (_mockAuthenticated) return true;
    return _authService.currentUser != null;
  }

  void _onLoginSuccess() {
    setState(() {
      _mockAuthenticated = true;
    });
  }

  void _onSignOut() async {
    await _authService.signOut();
    if (mounted) {
      setState(() {
        _mockAuthenticated = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAuthenticated) {
      return LoginScreen(
        authService: _authService,
        onLoginSuccess: _onLoginSuccess,
      );
    }

    return TrueLapHomeScreen(
      authService: _authService,
      onSignOut: _onSignOut,
      initialEvent: widget.initialEvent,
      initialRace: widget.initialRace,
      initialRaces: widget.initialRaces,
      initialHeat: widget.initialHeat,
      initialRankings: widget.initialRankings,
      initialParticipants: widget.initialParticipants,
      themeMode: widget.themeMode,
      onThemeModeChanged: widget.onThemeModeChanged,
    );
  }
}

class TrueLapHomeScreen extends StatefulWidget {
  final FirebaseAuthService? authService;
  final VoidCallback? onSignOut;
  final Event? initialEvent;
  final Race? initialRace;
  final List<Race>? initialRaces;
  final Heat? initialHeat;
  final List<RankedAthlete>? initialRankings;
  final List<Participant>? initialParticipants;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  const TrueLapHomeScreen({
    super.key,
    this.authService,
    this.onSignOut,
    this.initialEvent,
    this.initialRace,
    this.initialRaces,
    this.initialHeat,
    this.initialRankings,
    this.initialParticipants,
    this.themeMode = ThemeMode.dark,
    this.onThemeModeChanged,
  });

  @override
  State<TrueLapHomeScreen> createState() => _TrueLapHomeScreenState();
}

class _TrueLapHomeScreenState extends State<TrueLapHomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _selectedTabIndex = 1; // 0 = Tournaments, 1 = Race Control (Default), 2 = Results
  bool _isDesktopDrawerExpanded = true;
  TrueLapNavDestination _drawerDestination = TrueLapNavDestination.raceControl;
  int _athleteViewSubTab = 0; // 0 = Active Race Lanes, 1 = Master Player Repository
  String _repositorySearchQuery = '';
  String? _selectedCategoryFilter;

  // Active Competition Fixture Data
  late Event _currentEvent;
  late List<Race> _races;
  late Race _currentRace;
  late Map<String, Heat> _raceHeats;
  late Map<String, List<RankedAthlete>> _raceRankings;
  late List<Participant> _eventParticipants;
  late Heat _currentHeat;
  late MultiCameraSyncEngine _cameraSyncEngine;
  late List<RankedAthlete> _currentRankings;
  late final FirebaseAuthService _authService;
  late final FirestoreService _firestoreService;
  late final TournamentRaceControlController _tournamentController;
  late final TournamentRbacService _rbacService;
  late final DeviceRegistrationService _deviceRegistrationService;
  final ValueNotifier<int> _athletesRouteRevision = ValueNotifier<int>(0);
  bool _autoAdjudicateOnOpen = true;
  StreamSubscription<List<Race>>? _racesSubscription;
  StreamSubscription<List<DeviceRegistration>>? _deviceRegSub;
  List<DeviceRegistration> _registeredDevices = [];
  Timer? _liveRaceTimer;
  DateTime? _raceStartedAt;
  int _liveRaceElapsedMillis = 0;
  bool _hasLocalRecordings = false;
  bool _isThisDeviceFinishCamera = false;

  bool get _showRecordingsLink => _hasLocalRecordings || _isThisDeviceFinishCamera;

  @override
  void initState() {
    super.initState();

    _authService = widget.authService ?? FirebaseAuthService();
    _firestoreService = FirestoreService();
    _authService.authStateChanges.listen((_) {
      if (mounted) setState(() {});
    });

    _currentEvent = widget.initialEvent ?? Event(
      id: 'evt_competition_${DateTime.now().year}',
      orgId: 'org_primary',
      name: 'Athletics Championship 2026',
      venue: 'Main Synthetic Track & Field',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 2)),
      sessionPin: '482910',
    );
    DeviceSessionRegistry.instance.setSessionPin(_currentEvent.effectiveSessionPin);

    final defaultRace = widget.initialRace ?? const Race(
      id: 'race_100m_01',
      eventId: 'evt_competition_2026',
      sportType: 'ATHLETICS',
      category: 'Open Category',
      discipline: '100m Sprint',
      distanceMeters: 100,
      state: RaceLifecycleState.ready,
    );

    _races = widget.initialRaces ?? [
      defaultRace,
      const Race(
        id: 'race_200m_01',
        eventId: 'evt_competition_2026',
        sportType: 'ATHLETICS',
        category: 'Girls U-16',
        discipline: '200m Sprint',
        distanceMeters: 200,
        state: RaceLifecycleState.scheduled,
      ),
      const Race(
        id: 'race_400m_01',
        eventId: 'evt_competition_2026',
        sportType: 'ATHLETICS',
        category: 'Senior Men',
        discipline: '400m Sprint',
        distanceMeters: 400,
        state: RaceLifecycleState.scheduled,
      ),
    ];

    _currentRace = defaultRace;

    final defaultHeat = widget.initialHeat ?? const Heat(
      id: 'heat_100m_01',
      raceId: 'race_100m_01',
      heatNumber: 1,
      lanes: [],
    );

    _raceHeats = {
      defaultRace.id: defaultHeat,
    };

    _raceRankings = {
      defaultRace.id: widget.initialRankings ?? [],
    };

    _currentHeat = defaultHeat;
    _currentRankings = widget.initialRankings ?? [];
    _eventParticipants = widget.initialParticipants ?? [];

    _tournamentController = TournamentRaceControlController();
    _rbacService = TournamentRbacService();
    _deviceRegistrationService = DeviceRegistrationService();
    _seedInitialTournamentIntoController();
    _subscribeDeviceRegistrations();

    _cameraSyncEngine = MultiCameraSyncEngine();
    _cameraSyncEngine.registerCamera(const SynchronizedCameraStream(
      cameraId: 'cam_a_side',
      cameraName: 'Camera A: In-Line Finish (120 FPS)',
      perspective: CameraPerspective.finishLineSide,
      fps: 120,
      resolution: '1080p',
      localVideoPath: '/storage/cam_a.mp4',
      t0StartMicros: 0,
      clockOffsetMicros: 0,
      syncUncertaintyMillis: 0.8,
    ));

    _cameraSyncEngine.registerCamera(const SynchronizedCameraStream(
      cameraId: 'cam_b_front',
      cameraName: 'Camera B: Frontal Bib View (60 FPS)',
      perspective: CameraPerspective.finishLineFrontal,
      fps: 60,
      resolution: '1080p',
      localVideoPath: '/storage/cam_b.mp4',
      t0StartMicros: 0,
      clockOffsetMicros: 500,
      syncUncertaintyMillis: 1.2,
    ));

    // Auto-sync initial competition fixtures to Cloud Firestore if signed in
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_authService.currentUser != null) {
        _syncToCloudFirestore(showNotification: false);
      }
      _refreshRecordingDeviceEligibility();
    });

    // Listen for real-time race lifecycle updates from remote devices (Starter / Judge)
    _racesSubscription = _firestoreService.streamRaces(_currentEvent.id).listen((remoteRaces) {
      if (!mounted || remoteRaces.isEmpty) return;
      final matching = remoteRaces.where((r) => r.id == _currentRace.id).toList();
      if (matching.isNotEmpty) {
        final remoteCurrent = matching.first;
        if (remoteCurrent.state != _currentRace.state) {
          setState(() {
            _currentRace = remoteCurrent;
            final idx = _races.indexWhere((r) => r.id == remoteCurrent.id);
            if (idx != -1) {
              _races[idx] = remoteCurrent;
            }
          });
          if (remoteCurrent.state == RaceLifecycleState.inProgress) {
            _startLiveRaceClock();
          } else {
            _stopLiveRaceClock();
          }
        }
      }
    });
  }

  void _startLiveRaceClock() {
    _raceStartedAt ??= DateTime.now();
    _liveRaceTimer?.cancel();
    _liveRaceTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (mounted && _raceStartedAt != null) {
        setState(() {
          _liveRaceElapsedMillis = DateTime.now().difference(_raceStartedAt!).inMilliseconds;
        });
      }
    });
  }

  void _stopLiveRaceClock() {
    _liveRaceTimer?.cancel();
    _liveRaceTimer = null;
    _raceStartedAt = null;
    if (mounted) {
      setState(() {
        _liveRaceElapsedMillis = 0;
      });
    }
  }

  @override
  void dispose() {
    _racesSubscription?.cancel();
    _deviceRegSub?.cancel();
    _liveRaceTimer?.cancel();
    _tournamentController.dispose();
    _athletesRouteRevision.dispose();
    super.dispose();
  }

  void _subscribeDeviceRegistrations() {
    _deviceRegSub?.cancel();
    _deviceRegSub = _deviceRegistrationService.streamRegistrations(_currentEvent.id).listen(
      (regs) {
        if (mounted) {
          setState(() => _registeredDevices = regs);
        }
      },
      onError: (_) {},
    );
  }

  void _seedInitialTournamentIntoController() {
    final events = <TournamentEvent>[];
    for (int i = 0; i < _races.length; i++) {
      final r = _races[i];
      final h = _raceHeats[r.id] ??
          Heat(
            id: '${r.id}_heat_1',
            raceId: r.id,
            heatNumber: 1,
            lanes: const [],
          );
      final rId = '${r.id}_r1';
      events.add(
        TournamentEvent(
          id: r.id,
          tournamentId: _currentEvent.id,
          categoryId: 'cat_${r.category.toLowerCase().replaceAll(' ', '_')}',
          categoryName: r.category,
          discipline: r.discipline,
          distanceMeters: r.distanceMeters,
          sportType: r.sportType,
          rounds: [
            TournamentRound(
              id: rId,
              eventId: r.id,
              roundType: RoundType.preliminary,
              roundNumber: 1,
              heats: [h.copyWith(roundId: rId, roundType: RoundType.preliminary)],
            ),
          ],
        ),
      );
    }

    final initialHeatResults = <String, OfficialResult>{};
    for (final entry in _raceRankings.entries) {
      if (entry.value.isNotEmpty) {
        final h = _raceHeats[entry.key];
        if (h != null) {
          initialHeatResults[h.id] = OfficialResult(
            id: 'res_${h.id}',
            heatId: h.id,
            raceId: entry.key,
            version: 1,
            rankings: entry.value,
            refereeUserId: 'official_01',
            refereeSignature: 'SIG_OFFICIAL_01',
            signedAt: DateTime.now(),
            isPublished: true,
          );
        }
      }
    }

    final initialTournament = Tournament(
      id: _currentEvent.id,
      orgId: _currentEvent.orgId,
      name: _currentEvent.name,
      venue: _currentEvent.venue,
      laneCount: _currentEvent.laneCount,
      startDate: _currentEvent.startDate,
      endDate: _currentEvent.endDate,
      sessionPin: _currentEvent.effectiveSessionPin,
      categories: _races
          .map((r) => EventCategory(
                id: 'cat_${r.category.toLowerCase().replaceAll(' ', '_')}',
                eventId: _currentEvent.id,
                name: r.category,
              ))
          .toList(),
      events: events,
      participants: _eventParticipants,
      heatResults: initialHeatResults,
      scoringRules: _currentEvent.scoringRules,
    );

    final creatorId = _authService.currentUser?.uid ?? 'user_director_01';
    final ownedTournament = _rbacService.registerTournamentOwner(
      tournament: initialTournament,
      creatorUserId: creatorId,
      creatorName: _currentOperatorName ?? 'Tournament Director',
      creatorEmail: _authService.currentUser?.email ?? 'director@truelap.app',
    );
    _tournamentController.upsertTournament(ownedTournament, activateFirstHeat: true);
  }

  void _syncFromTournamentController() {
    final t = _tournamentController.activeTournament;
    final ev = _tournamentController.activeEvent;
    final h = _tournamentController.activeHeat;
    if (t == null || ev == null || h == null) return;

    setState(() {
      _currentEvent = t.toDomainEvent();
      _races = t.events.map((e) => e.toDomainRace()).toList();
      _currentRace = ev.toDomainRace(
        state: h.status == 'COMPLETED' ? RaceLifecycleState.approved : RaceLifecycleState.ready,
        activeHeatId: h.id,
      );
      _currentHeat = h;
      _raceHeats[ev.id] = h;
      _eventParticipants = List<Participant>.from(t.participants);
      final res = t.heatResults[h.id];
      _currentRankings = res?.rankings ?? [];
      _raceRankings[ev.id] = _currentRankings;
      DeviceSessionRegistry.instance.setSessionPin(_currentEvent.effectiveSessionPin);
    });
    _subscribeDeviceRegistrations();
  }

  Future<bool> _confirmSwitchIfTimingActive() async {
    if (_tournamentController.activeSession?.isTimingActive != true) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        title: const Text('Timing Session Active', style: TextStyle(color: Colors.white)),
        content: const Text(
          'A race timing session is currently active. Are you sure you want to switch race context?',
          style: TextStyle(color: TrueLapColors.textMuted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Stay Here')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.falseStartRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Switch Anyway'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _handleSwitchTournament(String tournamentId) async {
    if (_tournamentController.activeSession?.isTimingActive == true) {
      if (!await _confirmSwitchIfTimingActive()) return;
    }
    final future = _tournamentController.switchTournament(tournamentId, forceSwitch: true);
    _syncFromTournamentController();
    await future;
  }

  Future<void> _handleSelectHeat(String eventId, String roundId, String heatId) async {
    final t = _tournamentController.activeTournament;
    if (t == null) return;
    if (_tournamentController.activeSession?.isTimingActive == true) {
      if (!await _confirmSwitchIfTimingActive()) return;
    }
    final future = _tournamentController.selectRaceSession(
      tournamentId: t.id,
      eventId: eventId,
      roundId: roundId,
      heatId: heatId,
      forceSwitch: true,
    );
    _syncFromTournamentController();
    await future;
  }

  Future<void> _approveCurrentHeatResults() async {
    final session = _tournamentController.activeSession;
    if (session == null || _currentRankings.isEmpty) return;

    final official = OfficialResult(
      id: 'res_${session.heatId}_${DateTime.now().millisecondsSinceEpoch}',
      heatId: session.heatId,
      raceId: session.eventId,
      version: 1,
      rankings: _currentRankings,
      refereeUserId: _authService.currentUser?.uid ?? 'chief_judge_01',
      refereeSignature: 'SIG_${_authService.currentUser?.uid ?? 'CHIEF_JUDGE_01'}',
      signedAt: DateTime.now(),
      isPublished: true,
    );

    final progression = await _tournamentController.approveHeatAndProgress(
      tournamentId: session.tournamentId,
      eventId: session.eventId,
      roundId: session.roundId,
      heatId: session.heatId,
      result: official,
    );
    _syncFromTournamentController();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            progression.nextRoundGenerated
                ? 'Results Approved! Qualifiers calculated & Final round generated!'
                : 'Heat ${ _currentHeat.heatNumber } Official Results Approved!',
          ),
          backgroundColor: TrueLapColors.emeraldVerified,
        ),
      );
    }
  }

  Future<void> _handleNextRace() async {
    if (!await _confirmSwitchIfTimingActive()) return;
    final moved = await _tournamentController.advanceToNextHeat();
    if (moved) {
      _syncFromTournamentController();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Loaded ${_currentRace.category} — ${_currentRace.discipline} (Heat ${_currentHeat.heatNumber})'),
            backgroundColor: TrueLapColors.electricBlue,
          ),
        );
      }
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All heats and rounds in this tournament are completed!'),
          backgroundColor: TrueLapColors.amberWarning,
        ),
      );
    }
  }

  Future<void> _openTournamentWizard() async {
    final created = await Navigator.of(context).push<Tournament>(
      MaterialPageRoute(
        builder: (_) => TournamentSetupWizardScreen(
          orgId: _currentEvent.orgId,
          existingTemplates: _tournamentController.tournaments,
        ),
      ),
    );
    if (created != null) {
      final creatorId = _authService.currentUser?.uid ?? 'user_director_01';
      final owned = _rbacService.registerTournamentOwner(
        tournament: created,
        creatorUserId: creatorId,
        creatorName: _currentOperatorName ?? 'Tournament Director',
        creatorEmail: _authService.currentUser?.email ?? 'director@truelap.app',
      );
      await _tournamentController.upsertTournament(owned, activateFirstHeat: true);
      _syncFromTournamentController();
      setState(() => _selectedTabIndex = 1); // Automatically open Race Control
    }
  }

  void _confirmSignOut(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        title: const Row(
          children: [
            Icon(Icons.logout, color: TrueLapColors.falseStartRed, size: 22),
            SizedBox(width: 10),
            Text('Sign Out', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: const Text(
          'Are you sure you want to sign out of TrueLap? You will be returned to the login screen.',
          style: TextStyle(color: TrueLapColors.textWhite, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_logout'),
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.falseStartRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              if (widget.onSignOut != null) {
                widget.onSignOut!();
              } else {
                _authService.signOut();
              }
            },
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _openStarterConsole() {
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => StarterScreen(
          race: _currentRace,
          heat: _currentHeat,
          finishCameraPresenceStream: _firestoreService.streamFinishCameraPresence(_currentEvent.id),
          onStartTriggered: () async {
            final now = DateTime.now();
            final updatedRace = _currentRace.copyWith(state: RaceLifecycleState.inProgress);
            setState(() {
              _currentRace = updatedRace;
              final idx = _races.indexWhere((r) => r.id == updatedRace.id);
              if (idx != -1) {
                _races[idx] = updatedRace;
              }
            });
            _tournamentController.setTimingActive(true);

            // Persist race start state and broadcast T0 timing observation across network
            final t0Observation = TimingObservation(
              id: 't0_${_currentEvent.id}_${updatedRace.id}_${_currentHeat.id}_${now.millisecondsSinceEpoch}',
              raceId: updatedRace.id,
              heatId: _currentHeat.id,
              laneNumber: 0,
              bibNumber: 'GUN_T0',
              source: TimingSourceType.certifiedHardware,
              elapsedMillis: 0,
              uncertaintyMillis: 0.1,
              recordedAt: now,
            );

            String? broadcastError;
            try {
              await _firestoreService.saveRace(updatedRace);
              await _firestoreService.recordTimingObservation(t0Observation);
            } catch (e) {
              broadcastError = e.toString();
            }

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    broadcastError == null
                        ? 'Start Gun Triggered! T0 Locked & Broadcasted across all devices.'
                        : 'Start Gun Triggered locally, but Cloud Broadcast failed: $broadcastError',
                  ),
                  backgroundColor: broadcastError == null ? TrueLapColors.emeraldVerified : TrueLapColors.falseStartRed,
                ),
              );
            }
          },
          onFalseStartAborted: () async {
            final updatedRace = _currentRace.copyWith(state: RaceLifecycleState.scheduled);
            setState(() {
              _currentRace = updatedRace;
              final idx = _races.indexWhere((r) => r.id == updatedRace.id);
              if (idx != -1) {
                _races[idx] = updatedRace;
              }
            });
            _tournamentController.setTimingActive(true);

            try {
              await _firestoreService.saveRace(updatedRace);
            } catch (_) {
              // Silently handle offline fallback
            }

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('False Start Recall Dispatched! Siren Sounded.')),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _syncToCloudFirestore({bool showNotification = true}) async {
    try {
      int syncedCount = 0;

      // 1. Save Organization (optional / safe catch)
      try {
        await _firestoreService.saveOrganization(Organization(
          id: 'org_primary',
          name: 'Mahato Athletics Sports Federation',
          type: 'NATIONAL_FEDERATION',
          address: 'National Athletics Complex',
          createdAt: DateTime(2026, 1, 1),
        ));
      } catch (orgErr) {
        debugPrint('Org sync notice: $orgErr');
      }

      // 2. Save Active Event
      await _firestoreService.saveEvent(_currentEvent);
      syncedCount++;

      // 3. Save all Races
      for (final race in _races) {
        await _firestoreService.saveRace(race);
        syncedCount++;
      }

      // 4. Save all Heats
      for (final heat in _raceHeats.values) {
        await _firestoreService.saveHeat(heat);
        syncedCount++;
      }
      await _firestoreService.saveHeat(_currentHeat);

      // 5. Save all Registered Participants / Roster
      for (final p in _eventParticipants) {
        await _firestoreService.saveParticipant(p);
        syncedCount++;
      }

      // 6. Save Official Adjudication Results (if available)
      if (_currentRankings.isNotEmpty) {
        final officialResult = OfficialResult(
          id: 'result_${_currentRace.id}_${DateTime.now().millisecondsSinceEpoch}',
          raceId: _currentRace.id,
          heatId: _currentHeat.id,
          version: 1,
          rankings: _currentRankings,
          refereeUserId: _authService.currentUser?.uid ?? 'ref_lead',
          refereeSignature: 'sha256_sig_${_currentRace.id}',
          signedAt: DateTime.now(),
          isPublished: true,
        );
        await _firestoreService.publishOfficialResult(officialResult);
        syncedCount++;
      }

      // 7. Save Connected Device Sessions
      final devices = DeviceSessionRegistry.instance.devices;
      for (final dev in devices) {
        await _firestoreService.upsertDeviceSession(
          _currentEvent.id,
          DeviceSession(
            deviceId: dev.id,
            modelName: dev.deviceName,
            role: DeviceRole.values.firstWhere(
              (r) => r.name.toLowerCase() == dev.role.toLowerCase(),
              orElse: () => DeviceRole.starter,
            ),
            batteryLevel: dev.batteryLevel / 100.0,
            clockOffsetMillis: dev.clockOffsetMillis,
            uncertaintyMillis: dev.uncertaintyMillis,
            isReady: dev.isSyncLocked,
            lastHeartbeat: dev.lastHeartbeat,
          ),
        );
        syncedCount++;
      }

      if (showNotification && mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Synced $syncedCount competition records to Cloud Firestore (truelap-prod)!'),
            backgroundColor: TrueLapColors.emeraldVerified,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint('Firestore sync notice: $e');
      if (showNotification && mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Firestore sync notice: $e'),
            backgroundColor: TrueLapColors.amberWarning,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  String? get _currentOperatorName {
    final user = _authService.currentUser;
    if (user == null) return null;
    if (user.displayName != null && user.displayName!.trim().isNotEmpty) {
      return user.displayName!.trim();
    }
    if (user.email != null && user.email!.contains('@')) {
      return user.email!.split('@').first;
    }
    return user.email;
  }

  Future<void> _refreshRecordingDeviceEligibility() async {
    bool hasClips = false;
    if (_firestoreService.isFirebaseInitialized) {
      try {
        final clips = await LiveCameraService().listSavedRecordings();
        hasClips = clips.isNotEmpty;
      } catch (_) {}
    }

    final localId = DeviceSessionRegistry.instance.cachedIdentity.deviceId;
    bool isCameraRole = DeviceSessionRegistry.instance.devices.any(
      (d) => d.id == localId && d.role.toUpperCase().contains('CAMERA'),
    );

    if (!isCameraRole) {
      try {
        final regs = await DeviceRegistrationService().fetchRegistrations(_currentEvent.id);
        isCameraRole = regs.any(
          (r) => r.deviceId == localId && r.role == TrackDeviceRole.finishLineCamera && r.status.isOccupyingRole,
        );
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _hasLocalRecordings = hasClips;
        _isThisDeviceFinishCamera = isCameraRole;
      });
    }
  }

  void _openDeviceHub() {
    DeviceSessionRegistry.instance.setSessionPin(_currentEvent.effectiveSessionPin);
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => DeviceHubScreen(
          sessionPin: _currentEvent.effectiveSessionPin,
          eventId: _currentEvent.id,
          firestoreService: _firestoreService,
          currentUserName: _currentOperatorName,
          onProceedToStarter: () {
            Navigator.of(context).pop();
            _openStarterConsole();
          },
        ),
      ),
    ).then((_) => _refreshRecordingDeviceEligibility());
  }

  void _openPhotoFinish({String? initialVideoPath, bool startInLiveCameraMode = true}) {
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => FinishLineWorkspaceScreen(
          event: _currentEvent,
          race: _currentRace,
          heat: _currentHeat,
          cameraSyncEngine: _cameraSyncEngine,
          autoAdjudicateOnOpen: _autoAdjudicateOnOpen,
          startInLiveCameraMode: startInLiveCameraMode,
          initialVideoPath: initialVideoPath,
          observationStream: _firestoreService.streamObservations(_currentRace.id, _currentHeat.id),
          raceStream: _firestoreService.streamRaces(_currentEvent.id),
          onPresenceUpdate: ({required bool isOpen, required bool isArmed, required bool isRecording}) async {
            final devId = DeviceSessionRegistry.instance.cachedIdentity.deviceId;
            try {
              await _firestoreService.setFinishCameraPresence(
                eventId: _currentEvent.id,
                deviceId: devId,
                operatorName: _currentOperatorName ?? 'Finish Volunteer',
                isOpen: isOpen,
                isArmed: isArmed,
                isRecording: isRecording,
              );
            } catch (_) {}
          },
          onAdjudicationSubmitted: (evidence) {
            Navigator.of(context).pop();

            // Dynamically transform official photo-finish crossings into championship rankings
            final newRankings = evidence.annotatedCrossings.map((c) => RankedAthlete(
              rank: c.recommendedRank,
              laneNumber: c.laneNumber,
              bibNumber: c.bibNumber,
              participantName: c.athleteName,
              teamName: c.teamName,
              elapsedMillis: c.elapsedMillis,
              formattedTime: TimingEngine.formatElapsed(c.elapsedMillis),
              points: (evidence.annotatedCrossings.length + 1 - c.recommendedRank).clamp(1, 10).toInt(),
            )).toList();

            setState(() {
              if (newRankings.isNotEmpty) {
                _currentRankings = newRankings;
                _raceRankings[_currentRace.id] = newRankings;
              }
              _currentRace = _currentRace.copyWith(state: RaceLifecycleState.approved);
              final idx = _races.indexWhere((r) => r.id == _currentRace.id);
              if (idx != -1) {
                _races[idx] = _currentRace;
              }
            });

            _approveCurrentHeatResults();
            _syncToCloudFirestore(showNotification: false);

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Official Adjudication Sealed! Hash: ${evidence.evidencePackageHash.substring(0, 16)}... Standings updated!'),
                backgroundColor: TrueLapColors.emeraldVerified,
              ),
            );
          },
        ),
      ),
    ).then((_) => _refreshRecordingDeviceEligibility());
  }

  void _openScoreboard() {
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => ScoreboardTvScreen(
          event: _currentEvent,
          race: _currentRace,
          heat: _currentHeat,
          rankings: _currentRankings,
          isOfficial: _currentRace.state == RaceLifecycleState.approved,
          elapsedMillis: _liveRaceElapsedMillis,
        ),
      ),
    );
  }

  void _openRecordingsBrowser() {
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => RecordingsBrowserScreen(
          onOpenInPhotoFinish: (clip) {
            Navigator.of(context).pop();
            _openPhotoFinish(initialVideoPath: clip.filePath, startInLiveCameraMode: false);
          },
        ),
      ),
    ).then((_) => _refreshRecordingDeviceEligibility());
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _athletesRouteRevision.value++;
  }

  void _openParticipantRepositoryScreen() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Participant Repository')),
          body: ValueListenableBuilder<int>(
            valueListenable: _athletesRouteRevision,
            builder: (_, __, ___) => _buildAthletesTab(),
          ),
        ),
      ),
    );
  }

  void _showSwitchTournamentDialog() {
    final tournaments = _tournamentController.tournaments;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Switch Tournament'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: tournaments.map((t) {
              final isSelected = t.id == _tournamentController.activeTournament?.id;
              return ListTile(
                leading: Icon(
                  isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: TrueLapColors.cyanAccent,
                ),
                title: Text(t.name),
                subtitle: Text('${t.venue} • ${t.events.length} Events'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await _handleSwitchTournament(t.id);
                },
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  void _showAppSettingsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('App Settings & Theme'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.dark_mode),
              title: const Text('Dark Theme'),
              trailing: Radio<ThemeMode>(
                value: ThemeMode.dark,
                groupValue: widget.themeMode,
                onChanged: (m) {
                  if (m != null) widget.onThemeModeChanged?.call(m);
                  Navigator.of(ctx).pop();
                },
              ),
              onTap: () {
                widget.onThemeModeChanged?.call(ThemeMode.dark);
                Navigator.of(ctx).pop();
              },
            ),
            ListTile(
              leading: const Icon(Icons.light_mode),
              title: const Text('Light Theme'),
              trailing: Radio<ThemeMode>(
                value: ThemeMode.light,
                groupValue: widget.themeMode,
                onChanged: (m) {
                  if (m != null) widget.onThemeModeChanged?.call(m);
                  Navigator.of(ctx).pop();
                },
              ),
              onTap: () {
                widget.onThemeModeChanged?.call(ThemeMode.light);
                Navigator.of(ctx).pop();
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.verified_user),
              title: Text(_authService.currentUser?.email ?? 'Sign In / Cloud Account'),
              onTap: () {
                Navigator.of(ctx).pop();
                AuthDialog.show(
                  context,
                  authService: _authService,
                  onSyncRequested: () => _syncToCloudFirestore(showNotification: true),
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Done')),
        ],
      ),
    );
  }

  void _showAboutTrueLapDialog() {
    showAboutDialog(
      context: context,
      applicationName: 'TrueLap PRO',
      applicationVersion: '1.0.0',
      applicationLegalese: 'High-precision athletic timing, photo-finish adjudication & tournament control.',
    );
  }

  void _handleDrawerSelection(TrueLapNavDestination dest, {required bool isModalDrawer}) {
    if (isModalDrawer) {
      Navigator.of(context).pop();
    }
    setState(() => _drawerDestination = dest);

    switch (dest) {
      case TrueLapNavDestination.tournamentDashboard:
      case TrueLapNavDestination.categoriesEvents:
      case TrueLapNavDestination.raceSchedule:
        setState(() => _selectedTabIndex = 0);
        break;
      case TrueLapNavDestination.membersPermissions:
        final activeTrn = _tournamentController.activeTournament;
        if (activeTrn != null) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TournamentMembersScreen(
                tournament: activeTrn,
                rbacService: _rbacService,
                currentUserId: _authService.currentUser?.uid ?? 'user_director_01',
              ),
            ),
          );
        }
        break;
      case TrueLapNavDestination.switchTournament:
        _showSwitchTournamentDialog();
        break;
      case TrueLapNavDestination.participants:
        _openParticipantRepositoryScreen();
        break;
      case TrueLapNavDestination.raceControl:
      case TrueLapNavDestination.liveRace:
        setState(() => _selectedTabIndex = 1);
        break;
      case TrueLapNavDestination.raceHistory:
        _openRecordingsBrowser();
        break;
      case TrueLapNavDestination.eventResults:
      case TrueLapNavDestination.rankings:
      case TrueLapNavDestination.medalTally:
      case TrueLapNavDestination.reportsExports:
        setState(() => _selectedTabIndex = 2);
        break;
      case TrueLapNavDestination.deviceHub:
      case TrueLapNavDestination.registeredDevices:
      case TrueLapNavDestination.deviceHealth:
        _openDeviceHub();
        break;
      case TrueLapNavDestination.tournamentSettings:
      case TrueLapNavDestination.trackConfiguration:
      case TrueLapNavDestination.qualificationRules:
        _showEditCompetitionDialog();
        break;
      case TrueLapNavDestination.userRoleManagement:
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MembersAndAccessScreen(
              organizationId: _currentEvent.orgId,
              organizationName: _currentEvent.name,
              currentUserId: _authService.currentUser?.uid ?? 'user_director_01',
              membershipRepository: MembershipRepository(),
            ),
          ),
        );
        break;
      case TrueLapNavDestination.cloudSync:
        _syncToCloudFirestore(showNotification: true);
        break;
      case TrueLapNavDestination.appSettings:
        _showAppSettingsDialog();
        break;
      case TrueLapNavDestination.helpSupport:
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const OperatorManualScreen()),
        );
        break;
      case TrueLapNavDestination.aboutTrueLap:
        _showAboutTrueLapDialog();
        break;
      case TrueLapNavDestination.signOut:
        _confirmSignOut(context);
        break;
    }
  }

  void _openQrScanner() {
    QrScannerDialog.show(
      context,
      initialOperatorName: _currentOperatorName,
      onSessionJoined: (pin, role) async {
        final regDevices = DeviceSessionRegistry.instance.devices;
        final joinedDev = regDevices.isNotEmpty ? regDevices.last : null;
        final joinedOp = joinedDev?.operatorName ?? _currentOperatorName;
        final trackRole = role == 'STARTER_DEVICE'
            ? TrackDeviceRole.starterDevice
            : role == 'FINISH_CAMERA'
                ? TrackDeviceRole.finishLineCamera
                : role == 'PUBLIC_SCOREBOARD'
                    ? TrackDeviceRole.scoreboard
                    : TrackDeviceRole.chiefJudgeTablet;
        final regService = DeviceRegistrationService();
        final discovered = await regService.discoverCurrentDevice();
        try {
          await regService.registerDevice(
            eventId: _currentEvent.id,
            raceId: _currentRace.id,
            device: discovered,
            role: trackRole,
            actorUserId: _authService.currentUser?.uid ?? 'user_qr',
            operatorName: joinedOp ?? _currentOperatorName,
          );
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(e.toString()),
                backgroundColor: TrueLapColors.falseStartRed,
              ),
            );
          }
          return;
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Joined Session $pin as $role! Clock Synchronized.'),
              backgroundColor: TrueLapColors.emeraldVerified,
            ),
          );
        }
        if (role == 'STARTER_DEVICE') {
          _openStarterConsole();
        } else if (role == 'FINISH_CAMERA') {
          _openPhotoFinish(startInLiveCameraMode: true);
        } else if (role == 'JUDGE_CONSOLE') {
          _openPhotoFinish();
        } else if (role == 'PUBLIC_SCOREBOARD') {
          _openScoreboard();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 720;
    final isTablet = screenWidth >= 720 && screenWidth < 1100;
    final isDesktop = screenWidth >= 1100;

    final screenTitles = ['Tournaments', 'Race Control', 'Results'];
    final currentScreenTitle = screenTitles[_selectedTabIndex.clamp(0, 2)];
    final isLive = _currentRace.state == RaceLifecycleState.inProgress || _currentRace.state == RaceLifecycleState.started;

    final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
    final effectiveRole = _rbacService.resolveEffectiveRole(_currentEvent.id, currentUid);
    final effectivePerms = _rbacService.getMembership(_currentEvent.id, currentUid)?.effectivePermissions ??
        TournamentRoleMatrix.permissionsFor(effectiveRole);

    final drawerWidget = TrueLapNavigationDrawer(
      activeTournamentName: _currentEvent.name,
      activeRaceLabel: '${_currentRace.category} — ${_currentRace.discipline} (H${_currentHeat.heatNumber})',
      hasActiveRace: isLive,
      selectedDestination: _drawerDestination,
      isPermanent: isDesktop,
      isAuthenticated: _authService.currentUser != null,
      userDisplayName: _authService.currentUser?.displayName ?? _authService.currentUser?.email?.split('@').first,
      effectiveRole: effectiveRole,
      effectivePermissions: effectivePerms,
      onSelect: (dest) => _handleDrawerSelection(dest, isModalDrawer: !isDesktop),
    );

    final workspaceContent = Column(
      children: [
        if (_selectedTabIndex != 0)
          TournamentContextHeader(
            controller: _tournamentController,
            raceState: _currentRace.state,
            onSwitchTournament: _handleSwitchTournament,
            onSelectHeat: _handleSelectHeat,
          ),
        Expanded(
          child: IndexedStack(
            index: _selectedTabIndex,
            children: [
              TournamentsWorkspaceView(
                controller: _tournamentController,
                onCreateTournamentWizard: _openTournamentWizard,
                onDuplicateTournament: (src) async {
                  await _tournamentController.duplicateTournament(
                    sourceTournamentId: src.id,
                    newName: '${src.name} (Copy)',
                  );
                  _syncFromTournamentController();
                  setState(() {
                    _selectedTabIndex = 1;
                    _drawerDestination = TrueLapNavDestination.raceControl;
                  });
                },
                onOpenHeatInRaceControl: (tId, eId, rId, hId) async {
                  if (!await _confirmSwitchIfTimingActive()) return;
                  await _tournamentController.selectRaceSession(
                    tournamentId: tId,
                    eventId: eId,
                    roundId: rId,
                    heatId: hId,
                    forceSwitch: true,
                  );
                  _syncFromTournamentController();
                  setState(() {
                    _selectedTabIndex = 1;
                    _drawerDestination = TrueLapNavDestination.raceControl;
                  });
                },
                onOpenParticipantRepository: _openParticipantRepositoryScreen,
              ),
              RaceControlWorkspaceView(
                controller: _tournamentController,
                currentRace: _currentRace,
                currentHeat: _currentHeat,
                currentRankings: _currentRankings,
                registeredDevices: _registeredDevices,
                liveElapsedMillis: _liveRaceElapsedMillis,
                hasLocalRecordings: _showRecordingsLink,
                onOpenStarter: _openStarterConsole,
                onOpenPhotoFinish: _openPhotoFinish,
                onOpenDeviceHub: _openDeviceHub,
                onOpenRecordings: _openRecordingsBrowser,
                onApproveResults: _approveCurrentHeatResults,
                onNextRace: _handleNextRace,
                onEditLanes: _showEditCompetitionDialog,
              ),
              UnifiedResultsWorkspaceView(
                controller: _tournamentController,
                onOpenPhotoFinishEvidence: _openPhotoFinish,
                onOpenScoreboardTv: _openScoreboard,
              ),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      key: _scaffoldKey,
      drawer: isDesktop ? null : drawerWidget,
      appBar: AppBar(
        leading: IconButton(
          key: const Key('btn_open_drawer'),
          icon: const Icon(Icons.menu),
          tooltip: isDesktop ? 'Toggle Navigation Drawer' : 'Open Menu',
          onPressed: () {
            if (isDesktop) {
              setState(() => _isDesktopDrawerExpanded = !_isDesktopDrawerExpanded);
            } else {
              _scaffoldKey.currentState?.openDrawer();
            }
          },
        ),
        titleSpacing: 4,
        title: Row(
          children: [
            const Text('TrueLap', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(width: 4),
            const Text('PRO', style: TextStyle(color: TrueLapColors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 10)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    currentScreenTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    _currentEvent.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: TrueLapColors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!isMobile)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Chip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.bolt, color: TrueLapColors.emeraldVerified, size: 14),
                label: const Text('Sync: ±0.8ms', style: TextStyle(fontSize: 11, color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold)),
                backgroundColor: TrueLapColors.emeraldVerified.withValues(alpha: 0.12),
                side: const BorderSide(color: TrueLapColors.emeraldVerified),
              ),
            ),
          if (_selectedTabIndex == 1)
            IconButton(
              key: const Key('btn_open_qr_scanner'),
              icon: const Icon(Icons.qr_code_scanner, color: TrueLapColors.cyanAccent),
              tooltip: 'Join Session (QR / PIN)',
              onPressed: _openQrScanner,
            )
          else if (_selectedTabIndex == 0)
            IconButton(
              key: const Key('btn_appbar_new_tournament'),
              icon: const Icon(Icons.add_circle_outline, color: TrueLapColors.emeraldVerified),
              tooltip: 'New Tournament',
              onPressed: _openTournamentWizard,
            )
          else
            IconButton(
              key: const Key('btn_appbar_scoreboard'),
              icon: const Icon(Icons.tv, color: TrueLapColors.cyanAccent),
              tooltip: 'Open Scoreboard TV',
              onPressed: _openScoreboard,
            ),
        ],
      ),
      body: isDesktop
          ? Row(
              children: [
                if (_isDesktopDrawerExpanded)
                  SizedBox(width: 280, child: drawerWidget),
                Expanded(child: workspaceContent),
              ],
            )
          : isTablet
              ? Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _selectedTabIndex,
                      onDestinationSelected: (idx) {
                        if (idx == 3) {
                          _openDeviceHub();
                          return;
                        }
                        setState(() => _selectedTabIndex = idx);
                      },
                      labelType: NavigationRailLabelType.all,
                      destinations: const [
                        NavigationRailDestination(
                          icon: Icon(Icons.account_tree_outlined),
                          selectedIcon: Icon(Icons.account_tree),
                          label: Text('Tournaments'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.speed_outlined),
                          selectedIcon: Icon(Icons.speed),
                          label: Text('Race Control'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.emoji_events_outlined),
                          selectedIcon: Icon(Icons.emoji_events),
                          label: Text('Results'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.hub_outlined),
                          selectedIcon: Icon(Icons.hub),
                          label: Text('Devices'),
                        ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: workspaceContent),
                  ],
                )
              : workspaceContent,
      bottomNavigationBar: isMobile
          ? NavigationBar(
              selectedIndex: _selectedTabIndex,
              onDestinationSelected: (index) => setState(() => _selectedTabIndex = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.account_tree_outlined),
                  selectedIcon: Icon(Icons.account_tree, color: TrueLapColors.electricBlue),
                  label: 'Tournaments',
                ),
                NavigationDestination(
                  icon: Icon(Icons.speed_outlined),
                  selectedIcon: Icon(Icons.speed, color: TrueLapColors.electricBlue),
                  label: 'Race Control',
                ),
                NavigationDestination(
                  icon: Icon(Icons.emoji_events_outlined),
                  selectedIcon: Icon(Icons.emoji_events, color: TrueLapColors.electricBlue),
                  label: 'Results',
                ),
              ],
            )
          : null,
    );
  }

  void _showEditCompetitionDialog() {
    final eventNameController = TextEditingController(text: _currentEvent.name);
    final venueController = TextEditingController(text: _currentEvent.venue);
    final sessionPinController = TextEditingController(text: _currentEvent.effectiveSessionPin);
    final categoryController = TextEditingController(text: _currentRace.category);
    final disciplineController = TextEditingController(text: _currentRace.discipline);
    final distanceController = TextEditingController(text: _currentRace.distanceMeters.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        title: const Row(
          children: [
            Icon(Icons.edit_note, color: TrueLapColors.electricBlue, size: 22),
            SizedBox(width: 8),
            Text('Competition & Race Setup', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: eventNameController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Event / Championship Name', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: venueController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Track Venue / Stadium', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('input_event_session_pin'),
                controller: sessionPinController,
                maxLength: 6,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: TrueLapColors.cyanAccent, fontWeight: FontWeight.bold, letterSpacing: 2),
                decoration: const InputDecoration(
                  labelText: 'Event Session PIN (6 Digits)',
                  helperText: 'Tied to this event. Starter & camera devices use this PIN or QR to join.',
                  helperMaxLines: 2,
                  prefixIcon: Icon(Icons.pin, color: TrueLapColors.cyanAccent),
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: categoryController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Division / Category (e.g. Open Men, Boys U-16)', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: disciplineController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Discipline (e.g. 100m Final, 200m, 400m)', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: distanceController,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Distance (Meters)', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const Key('btn_open_event_wizard'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: TrueLapColors.cyanAccent,
                  side: const BorderSide(color: TrueLapColors.cyanAccent),
                ),
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('Open 5-Step Event Setup Wizard'),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).push(
                    MaterialBarPageRoute(
                      builder: (_) => EventSetupWizardScreen(
                        organizationId: _currentEvent.orgId,
                        organizationName: 'Mahato Athletics Sports Federation',
                        firestoreService: _firestoreService,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
            onPressed: () {
              if (eventNameController.text.trim().isNotEmpty && disciplineController.text.trim().isNotEmpty) {
                final pinText = sessionPinController.text.trim();
                final validatedPin = pinText.length == 6 ? pinText : _currentEvent.effectiveSessionPin;

                setState(() {
                  _currentEvent = _currentEvent.copyWith(
                    name: eventNameController.text.trim(),
                    venue: venueController.text.trim(),
                    sessionPin: validatedPin,
                  );
                  _currentRace = Race(
                    id: _currentRace.id,
                    eventId: _currentRace.eventId,
                    sportType: _currentRace.sportType,
                    category: categoryController.text.trim(),
                    discipline: disciplineController.text.trim(),
                    distanceMeters: int.tryParse(distanceController.text.trim()) ?? 100,
                    state: _currentRace.state,
                  );
                  final idx = _races.indexWhere((r) => r.id == _currentRace.id);
                  if (idx != -1) {
                    _races[idx] = _currentRace;
                  }
                });

                DeviceSessionRegistry.instance.setSessionPin(validatedPin);
                _firestoreService.saveEvent(_currentEvent).catchError((e) => debugPrint('Firestore saveEvent: $e'));

                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Event & Session PIN ($validatedPin) updated successfully!'),
                    backgroundColor: TrueLapColors.emeraldVerified,
                  ),
                );
              }
            },
            child: const Text('Save Setup'),
          ),
        ],
      ),
    );
  }

  void _switchActiveRace(Race race) {
    if (race.id == _currentRace.id) return;
    setState(() {
      _raceHeats[_currentRace.id] = _currentHeat;
      _raceRankings[_currentRace.id] = _currentRankings;

      _currentRace = race;
      _currentHeat = _raceHeats[race.id] ?? Heat(
        id: 'heat_${race.id}_01',
        raceId: race.id,
        heatNumber: 1,
        lanes: [],
      );
      _currentRankings = _raceRankings[race.id] ?? [];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Switched active race to ${race.category} — ${race.discipline}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showAddRaceDialog() {
    final disciplineController = TextEditingController(text: '200m Sprint');
    final categoryController = TextEditingController(text: 'Boys U-16');
    final distanceController = TextEditingController(text: '200');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        title: const Row(
          children: [
            Icon(Icons.add_circle_outline, color: TrueLapColors.electricBlue, size: 22),
            SizedBox(width: 8),
            Text('Add Race / Category', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: categoryController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Division / Category (e.g. Boys U-14, Girls U-16, Senior Men)',
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: disciplineController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Discipline (e.g. 100m, 200m, 400m, 800m, 4x100m Relay)',
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: distanceController,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Distance (Meters)',
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_add_race'),
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
            onPressed: () {
              final cat = categoryController.text.trim();
              final disc = disciplineController.text.trim();
              final dist = int.tryParse(distanceController.text.trim()) ?? 100;
              if (cat.isNotEmpty && disc.isNotEmpty) {
                final newRace = Race(
                  id: 'race_${DateTime.now().millisecondsSinceEpoch}',
                  eventId: _currentEvent.id,
                  sportType: 'ATHLETICS',
                  category: cat,
                  discipline: disc,
                  distanceMeters: dist,
                  state: RaceLifecycleState.scheduled,
                );
                setState(() {
                  _raceHeats[_currentRace.id] = _currentHeat;
                  _raceRankings[_currentRace.id] = _currentRankings;

                  _races = [..._races, newRace];
                  _currentRace = newRace;
                  _currentHeat = Heat(
                    id: 'heat_${newRace.id}_01',
                    raceId: newRace.id,
                    heatNumber: 1,
                    lanes: [],
                  );
                  _currentRankings = [];
                  _raceHeats[newRace.id] = _currentHeat;
                  _raceRankings[newRace.id] = [];
                });
                _firestoreService.saveRace(newRace).catchError((e) => debugPrint('Firestore saveRace: $e'));
                _firestoreService.saveHeat(_currentHeat).catchError((e) => debugPrint('Firestore saveHeat: $e'));
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Added new race: $cat — $disc'),
                    backgroundColor: TrueLapColors.emeraldVerified,
                  ),
                );
              }
            },
            child: const Text('Add Race'),
          ),
        ],
      ),
    );
  }

  void _showRegisterParticipantDialog() {
    final bibController = TextEditingController();
    final nameController = TextEditingController();
    final teamController = TextEditingController(text: 'Green House');
    final categoryController = TextEditingController(text: _currentRace.category);
    final seedTimeController = TextEditingController();
    String selectedGender = 'Male';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: TrueLapColors.darkSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: TrueLapColors.cardBorder),
          ),
          title: const Row(
            children: [
              Icon(Icons.person_add_alt_1, color: TrueLapColors.cyanAccent, size: 22),
              SizedBox(width: 8),
              Text('Register Athlete in Repository', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: bibController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Bib Number (e.g. 101)', filled: true, fillColor: TrueLapColors.darkCard),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Athlete Full Name', filled: true, fillColor: TrueLapColors.darkCard),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: teamController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Team / Club / House', filled: true, fillColor: TrueLapColors.darkCard),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: categoryController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Category (e.g. Boys U-16, Senior Men)', filled: true, fillColor: TrueLapColors.darkCard),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: selectedGender,
                        dropdownColor: TrueLapColors.darkCard,
                        decoration: const InputDecoration(labelText: 'Gender', filled: true, fillColor: TrueLapColors.darkCard),
                        items: ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g, style: const TextStyle(color: Colors.white)))).toList(),
                        onChanged: (val) {
                          if (val != null) setDialogState(() => selectedGender = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: seedTimeController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(labelText: 'Seed Time (sec)', hintText: '11.45', filled: true, fillColor: TrueLapColors.darkCard),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_register_participant'),
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
              onPressed: () {
                final bib = bibController.text.trim();
                final name = nameController.text.trim();
                final team = teamController.text.trim();
                final category = categoryController.text.trim();
                final seed = double.tryParse(seedTimeController.text.trim());

                if (bib.isNotEmpty && name.isNotEmpty) {
                  final newParticipant = Participant(
                    id: 'p_${DateTime.now().millisecondsSinceEpoch}_$bib',
                    eventId: _currentEvent.id,
                    name: name,
                    gender: selectedGender,
                    dob: category.isNotEmpty ? category : 'Open',
                    category: category.isNotEmpty ? category : 'Open',
                    teamName: team.isNotEmpty ? team : 'Unattached',
                    bibNumber: bib,
                    seedTimeSeconds: seed,
                  );

                  setState(() {
                    _eventParticipants = [..._eventParticipants, newParticipant];
                  });
                  _firestoreService.saveParticipant(newParticipant).catchError((e) => debugPrint('Firestore saveParticipant: $e'));

                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Registered #${newParticipant.bibNumber} ${newParticipant.name} into repository!'),
                      backgroundColor: TrueLapColors.emeraldVerified,
                    ),
                  );
                }
              },
              child: const Text('Register Athlete'),
            ),
          ],
        ),
      ),
    );
  }

  void _showImportMasterCsvDialog() {
    final csvController = TextEditingController(
      text: 'Bib,Name,Team,Gender,Category,SeedTime\n'
          '101,Aryan Sharma,Green House,Male,Boys U-16,11.41\n'
          '102,Dev Patel,Blue House,Male,Boys U-16,11.45\n'
          '103,Rohan Gupta,Red House,Male,Boys U-16,11.50\n'
          '104,Aditya Verma,Yellow House,Male,Boys U-16,11.62\n'
          '105,Kabir Khan,Green House,Male,Boys U-16,11.84\n'
          '201,Ananya Sen,Green House,Female,Girls U-16,12.30\n'
          '202,Diya Roy,Blue House,Female,Girls U-16,12.45\n'
          '203,Priya Das,Red House,Female,Girls U-16,12.60\n'
          '301,Vikram Rathore,Yellow House,Male,Senior Men,10.85\n'
          '302,Marcus Vance,Green House,Male,Senior Men,10.92\n'
          '303,Neil Armstrong,Blue House,Male,Senior Men,11.05\n'
          '304,Samuel Jackson,Red House,Male,Senior Men,11.20',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        title: const Row(
          children: [
            Icon(Icons.upload_file, color: TrueLapColors.cyanAccent, size: 20),
            SizedBox(width: 8),
            Text('Import Master Athlete Repository (CSV)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste Master Roster CSV (Bib, Name, Team, Gender, Category, SeedTime):',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: csvController,
                maxLines: 8,
                style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 11),
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.all(10),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_import_repo_csv'),
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.emeraldVerified),
            onPressed: () {
              final raw = csvController.text.trim();
              final rows = csv.decode(raw);
              final List<Participant> newParticipants = [];
              final startIdx = (rows.isNotEmpty && rows.first.isNotEmpty && rows.first[0].toString().toLowerCase().contains('bib')) ? 1 : 0;

              for (int i = startIdx; i < rows.length; i++) {
                final row = rows[i];
                if (row.length >= 2) {
                  final bib = row[0].toString().trim();
                  final name = row[1].toString().trim();
                  final team = row.length > 2 ? row[2].toString().trim() : 'Unattached';
                  final gender = row.length > 3 ? row[3].toString().trim() : 'Open';
                  final category = row.length > 4 ? row[4].toString().trim() : 'Open';
                  final seed = row.length > 5 ? double.tryParse(row[5].toString().trim()) : null;

                  if (bib.isNotEmpty && name.isNotEmpty) {
                    newParticipants.add(Participant(
                      id: 'p_${DateTime.now().millisecondsSinceEpoch}_$i',
                      eventId: _currentEvent.id,
                      name: name,
                      gender: gender,
                      dob: category,
                      category: category,
                      teamName: team,
                      bibNumber: bib,
                      seedTimeSeconds: seed,
                    ));
                  }
                }
              }

              if (newParticipants.isNotEmpty) {
                setState(() {
                  _eventParticipants = [..._eventParticipants, ...newParticipants];
                });
                for (final p in newParticipants) {
                  _firestoreService.saveParticipant(p).catchError((e) => debugPrint('Firestore saveParticipant: $e'));
                }
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Successfully imported ${newParticipants.length} athletes to Repository!'),
                    backgroundColor: TrueLapColors.emeraldVerified,
                  ),
                );
              }
            },
            child: const Text('Import to Repository'),
          ),
        ],
      ),
    );
  }

  void _loadSampleParticipantRepository() {
    setState(() {
      _eventParticipants = [
        Participant(id: 'p_101', eventId: _currentEvent.id, name: 'Aryan Sharma', gender: 'Male', dob: 'Boys U-16', category: 'Boys U-16', teamName: 'Green House', bibNumber: '101', seedTimeSeconds: 11.41),
        Participant(id: 'p_102', eventId: _currentEvent.id, name: 'Dev Patel', gender: 'Male', dob: 'Boys U-16', category: 'Boys U-16', teamName: 'Blue House', bibNumber: '102', seedTimeSeconds: 11.45),
        Participant(id: 'p_103', eventId: _currentEvent.id, name: 'Rohan Gupta', gender: 'Male', dob: 'Boys U-16', category: 'Boys U-16', teamName: 'Red House', bibNumber: '103', seedTimeSeconds: 11.50),
        Participant(id: 'p_104', eventId: _currentEvent.id, name: 'Aditya Verma', gender: 'Male', dob: 'Boys U-16', category: 'Boys U-16', teamName: 'Yellow House', bibNumber: '104', seedTimeSeconds: 11.62),
        Participant(id: 'p_105', eventId: _currentEvent.id, name: 'Kabir Khan', gender: 'Male', dob: 'Boys U-16', category: 'Boys U-16', teamName: 'Green House', bibNumber: '105', seedTimeSeconds: 11.84),
        Participant(id: 'p_201', eventId: _currentEvent.id, name: 'Ananya Sen', gender: 'Female', dob: 'Girls U-16', category: 'Girls U-16', teamName: 'Green House', bibNumber: '201', seedTimeSeconds: 12.30),
        Participant(id: 'p_202', eventId: _currentEvent.id, name: 'Diya Roy', gender: 'Female', dob: 'Girls U-16', category: 'Girls U-16', teamName: 'Blue House', bibNumber: '202', seedTimeSeconds: 12.45),
        Participant(id: 'p_203', eventId: _currentEvent.id, name: 'Priya Das', gender: 'Female', dob: 'Girls U-16', category: 'Girls U-16', teamName: 'Red House', bibNumber: '203', seedTimeSeconds: 12.60),
        Participant(id: 'p_301', eventId: _currentEvent.id, name: 'Vikram Rathore', gender: 'Male', dob: 'Senior Men', category: 'Senior Men', teamName: 'Yellow House', bibNumber: '301', seedTimeSeconds: 10.85),
        Participant(id: 'p_302', eventId: _currentEvent.id, name: 'Marcus Vance', gender: 'Male', dob: 'Senior Men', category: 'Senior Men', teamName: 'Green House', bibNumber: '302', seedTimeSeconds: 10.92),
        Participant(id: 'p_303', eventId: _currentEvent.id, name: 'Neil Armstrong', gender: 'Male', dob: 'Senior Men', category: 'Senior Men', teamName: 'Blue House', bibNumber: '303', seedTimeSeconds: 11.05),
        Participant(id: 'p_304', eventId: _currentEvent.id, name: 'Samuel Jackson', gender: 'Male', dob: 'Senior Men', category: 'Senior Men', teamName: 'Red House', bibNumber: '304', seedTimeSeconds: 11.20),
      ];
    });
    for (final p in _eventParticipants) {
      _firestoreService.saveParticipant(p).catchError((e) => debugPrint('Firestore saveParticipant: $e'));
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sample Repository loaded (12 athletes across Boys U-16, Girls U-16, Senior Men).')),
    );
  }

  void _clearRepository() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        title: const Text('Clear Player Repository?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          'This will remove all registered participants from the repository pool. Are you sure?',
          style: TextStyle(color: TrueLapColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_clear_repo'),
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.falseStartRed),
            onPressed: () {
              setState(() {
                _eventParticipants = [];
              });
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Player repository cleared.')),
              );
            },
            child: const Text('Clear Repository'),
          ),
        ],
      ),
    );
  }

  void _allocateParticipantToCurrentRace(Participant p, {int? laneNumber}) {
    if (_currentHeat.lanes.any((l) => l.participantId == p.id || l.bibNumber == p.bibNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${p.name} is already allocated to this race!')),
      );
      return;
    }

    final takenLanes = _currentHeat.lanes.map((l) => l.laneNumber).toSet();
    int targetLane = laneNumber ?? 1;
    if (laneNumber == null || takenLanes.contains(laneNumber)) {
      for (int i = 1; i <= 8; i++) {
        if (!takenLanes.contains(i)) {
          targetLane = i;
          break;
        }
      }
    }

    final newLane = Lane(
      laneNumber: targetLane,
      participantId: p.id,
      participantName: p.name,
      bibNumber: p.bibNumber,
      teamName: p.teamName,
    );

    setState(() {
      _currentHeat = _currentHeat.copyWith(
        lanes: [..._currentHeat.lanes, newLane]..sort((a, b) => a.laneNumber.compareTo(b.laneNumber)),
      );
      _raceHeats[_currentRace.id] = _currentHeat;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Allocated ${p.name} (#${p.bibNumber}) to Lane $targetLane of ${_currentRace.discipline}'),
        backgroundColor: TrueLapColors.emeraldVerified,
      ),
    );
  }

  void _showAllocatePlayersDialog() {
    if (_eventParticipants.isEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: TrueLapColors.darkSurface,
          title: const Text('Player Repository Empty', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: const Text(
            'There are no athletes in the Event Repository yet. Register athletes or import a master CSV first.',
            style: TextStyle(color: TrueLapColors.textMuted),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() => _athleteViewSubTab = 1);
                _showRegisterParticipantDialog();
              },
              child: const Text('Register Athlete'),
            ),
          ],
        ),
      );
      return;
    }

    final Set<String> selectedIds = {};
    String filterCategory = 'All';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final categories = {'All', ..._eventParticipants.map((p) => p.category ?? p.dob)};
          final matchingParticipants = _eventParticipants.where((p) {
            if (filterCategory == 'All') return true;
            return (p.category ?? p.dob) == filterCategory;
          }).toList();

          return AlertDialog(
            backgroundColor: TrueLapColors.darkSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: TrueLapColors.cardBorder),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.assignment_ind, color: TrueLapColors.electricBlue, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Allocate Athletes to ${_currentRace.category} — ${_currentRace.discipline}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Select athletes from the repository pool to assign into lanes:',
                  style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                ),
              ],
            ),
            content: SizedBox(
              width: 500,
              height: 400,
              child: Column(
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: categories.map((cat) {
                        final isSelected = filterCategory == cat;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(cat, style: TextStyle(color: isSelected ? Colors.black : Colors.white, fontSize: 11)),
                            selected: isSelected,
                            selectedColor: TrueLapColors.cyanAccent,
                            backgroundColor: TrueLapColors.darkCard,
                            onSelected: (_) => setDialogState(() => filterCategory = cat),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${selectedIds.length} Selected',
                        style: const TextStyle(color: TrueLapColors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      TextButton(
                        onPressed: () {
                          setDialogState(() {
                            if (selectedIds.length == matchingParticipants.length) {
                              selectedIds.clear();
                            } else {
                              selectedIds.addAll(matchingParticipants.map((p) => p.id));
                            }
                          });
                        },
                        child: Text(
                          selectedIds.length == matchingParticipants.length ? 'Deselect All' : 'Select All',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: TrueLapColors.cardBorder, height: 1),
                  Expanded(
                    child: ListView.builder(
                      itemCount: matchingParticipants.length,
                      itemBuilder: (ctx, i) {
                        final p = matchingParticipants[i];
                        final isAlreadyInRace = _currentHeat.lanes.any((l) => l.participantId == p.id);
                        final isChecked = selectedIds.contains(p.id);

                        return CheckboxListTile(
                          dense: true,
                          value: isAlreadyInRace || isChecked,
                          enabled: !isAlreadyInRace,
                          activeColor: TrueLapColors.electricBlue,
                          title: Row(
                            children: [
                              Text('#${p.bibNumber} ${p.name}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              const SizedBox(width: 6),
                              if (isAlreadyInRace)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text('ALREADY IN RACE', style: TextStyle(color: TrueLapColors.emeraldVerified, fontSize: 9, fontWeight: FontWeight.bold)),
                                ),
                            ],
                          ),
                          subtitle: Text(
                            '${p.teamName} • ${p.category ?? p.dob}${p.seedTimeSeconds != null ? ' • Seed: ${p.seedTimeSeconds}s' : ''}',
                            style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                          ),
                          onChanged: isAlreadyInRace
                              ? null
                              : (val) {
                                  setDialogState(() {
                                    if (val == true) {
                                      selectedIds.add(p.id);
                                    } else {
                                      selectedIds.remove(p.id);
                                    }
                                  });
                                },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
              ),
              OutlinedButton.icon(
                key: const Key('btn_auto_seed_allocate'),
                icon: const Icon(Icons.auto_awesome, size: 14, color: TrueLapColors.cyanAccent),
                label: const Text('Auto-Seed (Preferred Lanes)', style: TextStyle(color: TrueLapColors.cyanAccent, fontSize: 11)),
                onPressed: selectedIds.isEmpty
                    ? null
                    : () {
                        final selectedParticipants = _eventParticipants.where((p) => selectedIds.contains(p.id)).toList();
                        final generatedHeats = HeatGenerator.generateHeats(
                          raceId: _currentRace.id,
                          participants: selectedParticipants,
                          laneCount: 8,
                          mode: SeedingMode.serpentine,
                        );

                        if (generatedHeats.isNotEmpty) {
                          setState(() {
                            _currentHeat = generatedHeats.first;
                            _raceHeats[_currentRace.id] = _currentHeat;
                          });
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Auto-seeded ${selectedParticipants.length} athletes into preferred lanes (3, 4, 5, 2, 6, 1, 7, 8)!'),
                              backgroundColor: TrueLapColors.emeraldVerified,
                            ),
                          );
                        }
                      },
              ),
              ElevatedButton(
                key: const Key('btn_allocate_selected'),
                style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
                onPressed: selectedIds.isEmpty
                    ? null
                    : () {
                        final selectedParticipants = _eventParticipants.where((p) => selectedIds.contains(p.id)).toList();
                        final takenLanes = _currentHeat.lanes.map((l) => l.laneNumber).toSet();
                        final List<Lane> addedLanes = [];

                        for (final p in selectedParticipants) {
                          int targetLane = 1;
                          for (int lane = 1; lane <= 8; lane++) {
                            if (!takenLanes.contains(lane)) {
                              targetLane = lane;
                              takenLanes.add(lane);
                              break;
                            }
                          }
                          addedLanes.add(Lane(
                            laneNumber: targetLane,
                            participantId: p.id,
                            participantName: p.name,
                            bibNumber: p.bibNumber,
                            teamName: p.teamName,
                          ));
                        }

                        setState(() {
                          _currentHeat = _currentHeat.copyWith(
                            lanes: [..._currentHeat.lanes, ...addedLanes]..sort((a, b) => a.laneNumber.compareTo(b.laneNumber)),
                          );
                          _raceHeats[_currentRace.id] = _currentHeat;
                        });

                        Navigator.of(ctx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Allocated ${addedLanes.length} athletes into lanes!'),
                            backgroundColor: TrueLapColors.emeraldVerified,
                          ),
                        );
                      },
                child: const Text('Allocate Selected'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showImportCsvDialog() {
    final csvController = TextEditingController(
      text: 'Lane,Bib,Name,Team\n'
          '1,101,Aarav Kumar,Tigers\n'
          '2,102,Ben Taylor,Hawks\n'
          '3,103,Chris Evans,Eagles\n'
          '4,104,Dani Daniels,Falcons\n'
          '5,105,Ethan Smith,Tigers\n'
          '6,106,Felix Lee,Hawks\n'
          '7,107,George King,Eagles\n'
          '8,108,Hassan Ali,Falcons',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        title: const Row(
          children: [
            Icon(Icons.upload_file, color: TrueLapColors.cyanAccent, size: 20),
            SizedBox(width: 8),
            Text('Import Athlete Start List (CSV)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: SizedBox(
          width: 450,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste your CSV start list below (Format: Lane, Bib, Full Name, Team/House):',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: csvController,
                maxLines: 8,
                style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 11),
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.all(10),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.emeraldVerified),
            onPressed: () {
              final raw = csvController.text.trim();
              final rows = csv.decode(raw);
              final List<Lane> newLanes = [];
              final startIdx = (rows.isNotEmpty && rows.first.isNotEmpty && rows.first[0].toString().toLowerCase().contains('lane')) ? 1 : 0;
              for (int i = startIdx; i < rows.length; i++) {
                final row = rows[i];
                if (row.length >= 3) {
                  final laneNum = int.tryParse(row[0].toString().trim()) ?? (i - startIdx + 1);
                  final bib = row[1].toString().trim();
                  final name = row[2].toString().trim();
                  final team = row.length > 3 ? row[3].toString().trim() : 'Unattached';
                  if (bib.isNotEmpty && name.isNotEmpty) {
                    newLanes.add(Lane(
                      laneNumber: laneNum,
                      participantId: 'p_${DateTime.now().millisecondsSinceEpoch}_$i',
                      participantName: name,
                      bibNumber: bib,
                      teamName: team,
                    ));
                  }
                }
              }
              if (newLanes.isNotEmpty) {
                setState(() {
                  _currentHeat = _currentHeat.copyWith(lanes: newLanes);
                  _raceHeats[_currentRace.id] = _currentHeat;
                });
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Successfully imported ${newLanes.length} athletes to Heat!'),
                    backgroundColor: TrueLapColors.emeraldVerified,
                  ),
                );
              }
            },
            child: const Text('Import Roster'),
          ),
        ],
      ),
    );
  }

  void _clearRoster() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        title: const Text('Clear All Athletes?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: const Text(
          'This will remove all lanes from the current heat so you can start with a clean production start list. Are you sure?',
          style: TextStyle(color: TrueLapColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_clear_roster'),
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.falseStartRed),
            onPressed: () {
              setState(() {
                _currentHeat = _currentHeat.copyWith(lanes: []);
                _raceHeats[_currentRace.id] = _currentHeat;
                _currentRankings = [];
                _raceRankings[_currentRace.id] = [];
              });
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('All dummy athlete lanes and rankings cleared. Ready for official competition roster.'),
                  backgroundColor: TrueLapColors.emeraldVerified,
                ),
              );
            },
            child: const Text('Clear Roster'),
          ),
        ],
      ),
    );
  }

  void _loadSampleTrainingRoster() {
    setState(() {
      _currentHeat = _currentHeat.copyWith(
        lanes: const [
          Lane(laneNumber: 3, participantId: 'p_1', participantName: 'Aryan Sharma', bibNumber: '101', teamName: 'Green House'),
          Lane(laneNumber: 4, participantId: 'p_2', participantName: 'Dev Patel', bibNumber: '102', teamName: 'Blue House'),
          Lane(laneNumber: 2, participantId: 'p_3', participantName: 'Rohan Gupta', bibNumber: '103', teamName: 'Red House'),
          Lane(laneNumber: 5, participantId: 'p_4', participantName: 'Aditya Verma', bibNumber: '104', teamName: 'Yellow House'),
          Lane(laneNumber: 6, participantId: 'p_5', participantName: 'Kabir Khan', bibNumber: '105', teamName: 'Green House'),
          Lane(laneNumber: 1, participantId: 'p_6', participantName: 'Vihaan Joshi', bibNumber: '106', teamName: 'Blue House'),
          Lane(laneNumber: 7, participantId: 'p_7', participantName: 'Arjun Reddy', bibNumber: '107', teamName: 'Red House'),
          Lane(laneNumber: 8, participantId: 'p_8', participantName: 'Reyansh Roy', bibNumber: '108', teamName: 'Yellow House'),
        ],
      );
      _raceHeats[_currentRace.id] = _currentHeat;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sample training heat loaded (8 athletes across 8 lanes).')),
    );
  }

  void _removeAthlete(int laneNumber) {
    setState(() {
      _currentHeat = _currentHeat.copyWith(
        lanes: _currentHeat.lanes.where((l) => l.laneNumber != laneNumber).toList(),
      );
      _raceHeats[_currentRace.id] = _currentHeat;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Lane $laneNumber removed from heat.')),
    );
  }

  Widget _buildDashboardTab() {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Current Race Status Hero Card
          Card(
            color: TrueLapColors.darkCard,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: TrueLapColors.amberWarning.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'RACE READY — CALL ON TRACK',
                            style: TextStyle(
                              color: TrueLapColors.amberWarning,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Heat 1 of 1',
                            style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                          ),
                          IconButton(
                            key: const Key('btn_edit_competition'),
                            icon: const Icon(Icons.edit_note, size: 18, color: TrueLapColors.cyanAccent),
                            tooltip: 'Edit Competition & Race Setup',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            onPressed: _showEditCompetitionDialog,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${_currentRace.category} — ${_currentRace.discipline}',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        key: const Key('btn_switch_race_menu'),
                        tooltip: 'Switch or Add Race',
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: TrueLapColors.electricBlue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: TrueLapColors.electricBlue.withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${_races.length} Races',
                                style: const TextStyle(color: TrueLapColors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 11),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.arrow_drop_down, color: TrueLapColors.cyanAccent, size: 16),
                            ],
                          ),
                        ),
                        onSelected: (val) {
                          if (val == '__add__') {
                            _showAddRaceDialog();
                          } else if (val == '__configure_event__') {
                            _showEditCompetitionDialog();
                          } else {
                            final match = _races.firstWhere((r) => r.id == val);
                            _switchActiveRace(match);
                          }
                        },
                        itemBuilder: (ctx) => [
                          ..._races.map((r) => PopupMenuItem(
                            value: r.id,
                            child: Row(
                              children: [
                                if (r.id == _currentRace.id)
                                  const Icon(Icons.check, color: TrueLapColors.emeraldVerified, size: 16)
                                else
                                  const SizedBox(width: 16),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${r.category} — ${r.discipline}',
                                    style: TextStyle(
                                      fontWeight: r.id == _currentRace.id ? FontWeight.bold : FontWeight.normal,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          )),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: '__configure_event__',
                            child: Row(
                              children: [
                                Icon(Icons.settings, color: TrueLapColors.cyanAccent, size: 16),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Configure Event & Session PIN',
                                    style: TextStyle(color: TrueLapColors.cyanAccent, fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: '__add__',
                            child: Row(
                              children: [
                                Icon(Icons.add_circle, color: TrueLapColors.electricBlue, size: 16),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Add New Race / Category',
                                    style: TextStyle(color: TrueLapColors.electricBlue, fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _currentHeat.lanes.isEmpty
                        ? '0 Athletes Enrolled in Race • ${_eventParticipants.length} in Master Repository'
                        : '${_currentHeat.lanes.length} Athletes Enrolled in Race • Lanes ${_currentHeat.lanes.map((l) => l.laneNumber).join(", ")} • ${_eventParticipants.length} in Master Repository',
                    style: const TextStyle(fontSize: 12, color: TrueLapColors.textMuted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          key: const Key('home_btn_starter'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.electricBlue,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                          ),
                          icon: const Icon(Icons.timer, size: 18),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('STARTER CONSOLE', maxLines: 1),
                          ),
                          onPressed: _openStarterConsole,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ElevatedButton.icon(
                              key: const Key('home_btn_photo_finish'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF334155),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              ),
                              icon: const Icon(Icons.camera, size: 18),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('PHOTO-FINISH', maxLines: 1),
                              ),
                              onPressed: _openPhotoFinish,
                            ),
                            const SizedBox(height: 4),
                            InkWell(
                              key: const Key('btn_dashboard_toggle_adjudication_mode'),
                              onTap: () => setState(() => _autoAdjudicateOnOpen = !_autoAdjudicateOnOpen),
                              child: Text(
                                _autoAdjudicateOnOpen ? 'Mode: Auto AI (Tap to toggle)' : 'Mode: Manual (Tap to toggle)',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: _autoAdjudicateOnOpen ? TrueLapColors.emeraldVerified : TrueLapColors.textMuted,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Operational Modules Grid
          const Text(
            'RACE MANAGEMENT MODULES',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: TrueLapColors.textMuted, letterSpacing: 1.0),
          ),
          const SizedBox(height: 10),

          GridView.count(
            crossAxisCount: screenWidth > 800 ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: isMobile ? 1.05 : 1.35,
            children: [
              _buildModuleCard(
                key: const Key('card_device_hub'),
                icon: Icons.hub,
                title: 'Device Hub',
                subtitle: 'PIN: 482910 • Pair Trackside Devices',
                color: TrueLapColors.electricBlue,
                onTap: _openDeviceHub,
              ),
              _buildModuleCard(
                key: const Key('card_starter_screen'),
                icon: Icons.sports_score,
                title: 'Starter Gun',
                subtitle: 'Acoustic / Strobe Trigger',
                color: TrueLapColors.emeraldVerified,
                onTap: _openStarterConsole,
              ),
              _buildModuleCard(
                key: const Key('card_photo_finish_screen'),
                icon: Icons.slow_motion_video,
                title: 'Adjudication',
                subtitle: '120 FPS Hairline Review',
                color: TrueLapColors.cyanAccent,
                onTap: _openPhotoFinish,
              ),
              _buildModuleCard(
                key: const Key('card_scoreboard_tv'),
                icon: Icons.tv,
                title: 'Scoreboard TV',
                subtitle: '16:9 Landscape Podium',
                color: TrueLapColors.amberWarning,
                onTap: _openScoreboard,
              ),
              if (_showRecordingsLink)
                _buildModuleCard(
                  key: const Key('card_recordings_browser'),
                  icon: Icons.video_library,
                  title: 'Recordings',
                  subtitle: 'Local Race Video Vault',
                  color: TrueLapColors.emeraldVerified,
                  onTap: _openRecordingsBrowser,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRaceOperationsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: TrueLapColors.electricBlue, child: Icon(Icons.hub, color: Colors.white)),
            title: const Text('Multi-Device Hub & Clock Synchronization', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Pair Starter phone, finish camera, scoreboard and judge tablet'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openDeviceHub,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: TrueLapColors.emeraldVerified, child: Icon(Icons.timer, color: Colors.white)),
            title: const Text('Outdoor Starter Console', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Marks, Set, Start gun strobe, False-start recall alarm'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openStarterConsole,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: TrueLapColors.cyanAccent, child: Icon(Icons.camera_indoor, color: Colors.black)),
            title: const Text('Photo-Finish Workspace', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Frame-by-frame 120 FPS scrubber, torso alignment, evidence seal'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openPhotoFinish,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: TrueLapColors.amberWarning, child: Icon(Icons.tv, color: Colors.white)),
            title: const Text('Live TV Scoreboard Display', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Large-screen stadium mode with real-time running clock and podium'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _openScoreboard,
          ),
        ),
        if (_showRecordingsLink) ...[
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              key: const Key('tile_recordings_browser'),
              leading: const CircleAvatar(backgroundColor: TrueLapColors.emeraldVerified, child: Icon(Icons.video_library, color: Colors.white)),
              title: const Text('Race Recordings Vault', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Browse local high-speed finish videos & SHA-256 hashes'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openRecordingsBrowser,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAthletesTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: const Color(0xFF0F172A),
          child: Row(
            children: [
              Expanded(
                child: SegmentedButton<int>(
                  key: const Key('segment_athletes_view'),
                  segments: [
                    ButtonSegment(
                      value: 0,
                      icon: const Icon(Icons.directions_run, size: 16),
                      label: Text('Race Lanes (${_currentHeat.lanes.length})', style: const TextStyle(fontSize: 12)),
                    ),
                    ButtonSegment(
                      value: 1,
                      icon: const Icon(Icons.folder_shared, size: 16),
                      label: Text('Player Repo (${_eventParticipants.length})', style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                  selected: {_athleteViewSubTab},
                  onSelectionChanged: (val) => setState(() => _athleteViewSubTab = val.first),
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    selectedBackgroundColor: TrueLapColors.electricBlue,
                    selectedForegroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _athleteViewSubTab == 0
              ? _buildRaceLanesView()
              : _buildPlayerRepositoryView(),
        ),
      ],
    );
  }

  Widget _buildRaceLanesView() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerBg = isDark ? const Color(0xFF1E293B) : theme.colorScheme.surfaceContainerHighest;
    final onSurface = theme.colorScheme.onSurface;
    final accent = isDark ? TrueLapColors.cyanAccent : TrueLapColors.electricBlue;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: headerBg,
            border: Border(bottom: BorderSide(color: isDark ? TrueLapColors.cardBorder : theme.dividerColor)),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      '${_currentRace.category} — ${_currentRace.discipline}',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: onSurface),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: TrueLapColors.electricBlue.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_currentHeat.lanes.length} Lanes',
                      style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    key: const Key('btn_allocate_from_repo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.cyanAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.group_add, size: 14),
                    label: const Text('Allocate', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: _showAllocatePlayersDialog,
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_add_athlete'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.person_add, size: 14),
                    label: const Text('+ Lane', style: TextStyle(fontSize: 11)),
                    onPressed: _showAddAthleteDialog,
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_import_csv'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.upload_file, size: 14),
                    label: const Text('CSV', style: TextStyle(fontSize: 11)),
                    onPressed: _showImportCsvDialog,
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'More Options',
                    icon: Icon(Icons.more_vert, size: 18, color: onSurface),
                    onSelected: (val) {
                      if (val == 'clear') _clearRoster();
                      if (val == 'sample') _loadSampleTrainingRoster();
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'clear',
                        child: Row(
                          children: [
                            Icon(Icons.delete_sweep, color: TrueLapColors.falseStartRed, size: 16),
                            SizedBox(width: 8),
                            Expanded(child: Text('Clear Roster (Start Fresh)', overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'sample',
                        child: Row(
                          children: [
                            Icon(Icons.fitness_center, color: TrueLapColors.cyanAccent, size: 16),
                            SizedBox(width: 8),
                            Expanded(child: Text('Load Sample Training Heat', overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _currentHeat.lanes.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.people_outline, size: 48, color: TrueLapColors.textMuted),
                        const SizedBox(height: 12),
                        Text(
                          'No Athletes Enrolled in Current Heat',
                          style: TextStyle(color: onSurface, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Allocate athletes from the Event Repository (${_eventParticipants.length} available), import a CSV start list, or add lanes manually.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            ElevatedButton.icon(
                              key: const Key('btn_allocate_from_repo_empty'),
                              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
                              icon: const Icon(Icons.group_add, size: 16),
                              label: const Text('Allocate from Repository'),
                              onPressed: _showAllocatePlayersDialog,
                            ),
                            ElevatedButton.icon(
                              key: const Key('btn_add_first_athlete'),
                              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
                              icon: const Icon(Icons.person_add, size: 16),
                              label: const Text('Add Athlete'),
                              onPressed: _showAddAthleteDialog,
                            ),
                            OutlinedButton.icon(
                              key: const Key('btn_import_csv_empty'),
                              icon: const Icon(Icons.upload_file, size: 16),
                              label: const Text('Import CSV'),
                              onPressed: _showImportCsvDialog,
                            ),
                            TextButton.icon(
                              key: const Key('btn_load_sample_empty'),
                              icon: const Icon(Icons.fitness_center, size: 16),
                              label: const Text('Load Sample Heat'),
                              onPressed: _loadSampleTrainingRoster,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _currentHeat.lanes.length,
                  itemBuilder: (context, index) {
                    final lane = _currentHeat.lanes[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF334155),
                          child: Text('L${lane.laneNumber}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                        ),
                        title: Text(
                          '#${lane.bibNumber} — ${lane.participantName}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          lane.teamName,
                          style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text('CHECKED-IN', style: TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 10)),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: TrueLapColors.textMuted),
                              tooltip: 'Remove from Heat',
                              onPressed: () => _removeAthlete(lane.laneNumber),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPlayerRepositoryView() {
    final categories = {'All', ..._eventParticipants.map((p) => p.category ?? p.dob)};
    final filteredParticipants = _eventParticipants.where((p) {
      if (_selectedCategoryFilter != null && _selectedCategoryFilter != 'All') {
        if ((p.category ?? p.dob) != _selectedCategoryFilter) return false;
      }
      if (_repositorySearchQuery.trim().isNotEmpty) {
        final q = _repositorySearchQuery.trim().toLowerCase();
        final matchesName = p.name.toLowerCase().contains(q);
        final matchesBib = p.bibNumber.toLowerCase().contains(q);
        final matchesTeam = p.teamName.toLowerCase().contains(q);
        if (!matchesName && !matchesBib && !matchesTeam) return false;
      }
      return true;
    }).toList();

    final repoTheme = Theme.of(context);
    final repoIsDark = repoTheme.brightness == Brightness.dark;
    final repoHeaderBg = repoIsDark ? const Color(0xFF1E293B) : repoTheme.colorScheme.surfaceContainerHighest;

    return Column(
      children: [
        // Action Bar for Repository
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: repoHeaderBg,
            border: Border(bottom: BorderSide(color: repoIsDark ? TrueLapColors.cardBorder : repoTheme.dividerColor)),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'EVENT REPOSITORY (${_eventParticipants.length} ATHLETES)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: TrueLapColors.textMuted, letterSpacing: 0.8),
                overflow: TextOverflow.ellipsis,
              ),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ElevatedButton.icon(
                    key: const Key('btn_register_athlete_repo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.cyanAccent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.person_add, size: 14),
                    label: const Text('Register', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    onPressed: _showRegisterParticipantDialog,
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_import_repo_csv'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                    icon: const Icon(Icons.upload_file, size: 14),
                    label: const Text('Master CSV', style: TextStyle(fontSize: 11)),
                    onPressed: _showImportMasterCsvDialog,
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'More Options',
                    icon: Icon(Icons.more_vert, size: 18, color: repoTheme.colorScheme.onSurface),
                    onSelected: (val) {
                      if (val == 'sample') _loadSampleParticipantRepository();
                      if (val == 'clear') _clearRepository();
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'sample',
                        child: Row(
                          children: [
                            Icon(Icons.fitness_center, color: TrueLapColors.cyanAccent, size: 16),
                            SizedBox(width: 8),
                            Expanded(child: Text('Load Sample Roster (12 Athletes)', overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'clear',
                        child: Row(
                          children: [
                            Icon(Icons.delete_sweep, color: TrueLapColors.falseStartRed, size: 16),
                            SizedBox(width: 8),
                            Expanded(child: Text('Clear Repository', overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        // Search & Category Filter
        Builder(builder: (context) {
          final theme = Theme.of(context);
          final isDark = theme.brightness == Brightness.dark;
          final onSurface = theme.colorScheme.onSurface;
          final surfaceBg = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
          final fieldBg = isDark ? TrueLapColors.darkCard : theme.colorScheme.surfaceContainerHighest;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: surfaceBg,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  style: TextStyle(color: onSurface, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search athlete by name, bib number, or team...',
                    hintStyle: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                    prefixIcon: const Icon(Icons.search, size: 18, color: TrueLapColors.textMuted),
                    filled: true,
                    fillColor: fieldBg,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  ),
                  onChanged: (val) => setState(() => _repositorySearchQuery = val),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: categories.map((cat) {
                      final isSelected = (_selectedCategoryFilter ?? 'All') == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(cat, style: TextStyle(color: isSelected ? Colors.black : onSurface, fontSize: 11)),
                          selected: isSelected,
                          selectedColor: TrueLapColors.cyanAccent,
                          backgroundColor: fieldBg,
                          onSelected: (_) => setState(() => _selectedCategoryFilter = cat),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          );
        }),

        // Athletes List or Empty State
        Expanded(
          child: _eventParticipants.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.folder_shared_outlined, size: 48, color: TrueLapColors.textMuted),
                        const SizedBox(height: 12),
                        Text(
                          'Event Player Repository is Empty',
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Register athletes or import a master CSV for this championship. You can then allocate athletes across different race categories and heats.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            ElevatedButton.icon(
                              key: const Key('btn_register_first_participant'),
                              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
                              icon: const Icon(Icons.person_add, size: 16),
                              label: const Text('Register Athlete'),
                              onPressed: _showRegisterParticipantDialog,
                            ),
                            OutlinedButton.icon(
                              key: const Key('btn_import_repo_csv_empty'),
                              icon: const Icon(Icons.upload_file, size: 16),
                              label: const Text('Import Master CSV'),
                              onPressed: _showImportMasterCsvDialog,
                            ),
                            TextButton.icon(
                              key: const Key('btn_load_sample_repo_empty'),
                              icon: const Icon(Icons.fitness_center, size: 16),
                              label: const Text('Load Sample Roster (12 Athletes)'),
                              onPressed: _loadSampleParticipantRepository,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filteredParticipants.length,
                  itemBuilder: (ctx, i) {
                    final p = filteredParticipants[i];
                    final isAllocated = _currentHeat.lanes.any((l) => l.participantId == p.id);
                    final allocatedLane = isAllocated
                        ? _currentHeat.lanes.firstWhere((l) => l.participantId == p.id).laneNumber
                        : null;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFF334155),
                          child: Text('#${p.bibNumber}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 12)),
                        ),
                        title: Text(
                          p.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${p.teamName} • ${p.category ?? p.dob} • ${p.gender}${p.seedTimeSeconds != null ? ' • Seed: ${p.seedTimeSeconds}s' : ''}',
                          style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isAllocated)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text('IN RACE (L$allocatedLane)', style: const TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 10)),
                              )
                            else
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: TrueLapColors.electricBlue,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  minimumSize: const Size(0, 28),
                                ),
                                icon: const Icon(Icons.add, size: 12),
                                label: Text('Allocate to ${_currentRace.discipline}', style: const TextStyle(fontSize: 10)),
                                onPressed: () => _allocateParticipantToCurrentRace(p),
                              ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: TrueLapColors.textMuted),
                              tooltip: 'Remove from Repository',
                              onPressed: () {
                                setState(() {
                                  _eventParticipants = _eventParticipants.where((item) => item.id != p.id).toList();
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showAddAthleteDialog() {
    final bibController = TextEditingController();
    final nameController = TextEditingController();
    final teamController = TextEditingController(text: 'Green House');
    int selectedLane = (_currentHeat.lanes.length + 1).clamp(1, 8);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: TrueLapColors.darkSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: TrueLapColors.cardBorder),
          ),
          title: const Text('Enroll Athlete to Heat', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: bibController,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Bib Number (e.g. 109)', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nameController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Athlete Full Name', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: teamController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'House / Team Name', filled: true, fillColor: TrueLapColors.darkCard),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: selectedLane,
                dropdownColor: TrueLapColors.darkCard,
                decoration: const InputDecoration(labelText: 'Assigned Lane', filled: true, fillColor: TrueLapColors.darkCard),
                items: List.generate(8, (i) => i + 1).map((laneNum) {
                  return DropdownMenuItem(value: laneNum, child: Text('Lane $laneNum', style: const TextStyle(color: Colors.white)));
                }).toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedLane = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel', style: TextStyle(color: TrueLapColors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
              onPressed: () {
                if (bibController.text.trim().isNotEmpty && nameController.text.trim().isNotEmpty) {
                  final newLane = Lane(
                    laneNumber: selectedLane,
                    participantId: 'p_${DateTime.now().millisecondsSinceEpoch}',
                    participantName: nameController.text.trim(),
                    bibNumber: bibController.text.trim(),
                    teamName: teamController.text.trim(),
                  );
                  setState(() {
                    _currentHeat = _currentHeat.copyWith(
                      lanes: [..._currentHeat.lanes, newLane]..sort((a, b) => a.laneNumber.compareTo(b.laneNumber)),
                    );
                    _raceHeats[_currentRace.id] = _currentHeat;
                  });
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('Enroll Athlete'),
            ),
          ],
        ),
      ),
    );
  }

  void _clearRankings() {
    setState(() {
      _currentRankings = [];
      _currentRace = _currentRace.copyWith(state: RaceLifecycleState.scheduled);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Championship standings and race results cleared.')),
    );
  }

  Widget _buildChampionshipTab() {
    // Dynamically calculate house championship points from current race rankings
    final Map<String, int> houseScores = {};
    for (final r in _currentRankings) {
      houseScores[r.teamName] = (houseScores[r.teamName] ?? 0) + r.points;
    }
    for (final lane in _currentHeat.lanes) {
      houseScores.putIfAbsent(lane.teamName, () => 0);
    }

    final sortedHouses = houseScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final medalColors = [
      TrueLapColors.goldMedal,
      TrueLapColors.silverMedal,
      TrueLapColors.bronzeMedal,
      Colors.white,
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'HOUSE CHAMPIONSHIP STANDINGS',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: TrueLapColors.textMuted, letterSpacing: 1.0),
              ),
              if (_currentRankings.isNotEmpty)
                TextButton.icon(
                  key: const Key('btn_reset_standings'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: const Size(0, 28),
                  ),
                  icon: const Icon(Icons.refresh, size: 14, color: TrueLapColors.textMuted),
                  label: const Text('Reset', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11)),
                  onPressed: _clearRankings,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (sortedHouses.isEmpty)
            Card(
              color: TrueLapColors.darkCard,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.emoji_events_outlined, size: 48, color: TrueLapColors.textMuted),
                    const SizedBox(height: 12),
                    const Text(
                      'No Standings Recorded Yet',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Enroll athletes, run the race, and seal photo-finish adjudication to compute live house points and rankings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            )
          else
            ...List.generate(sortedHouses.length, (i) {
              final entry = sortedHouses[i];
              final rankStr = i == 0 ? '1st Place' : i == 1 ? '2nd Place' : i == 2 ? '3rd Place' : '${i + 1}th Place';
              final color = i < medalColors.length ? medalColors[i] : Colors.white;
              return _buildHouseRankCard(rankStr, entry.key, '${entry.value} Points', color);
            }),

          const SizedBox(height: 24),
          ElevatedButton.icon(
            key: const Key('btn_generate_winner_cert'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _currentRankings.isEmpty ? const Color(0xFF334155) : TrueLapColors.electricBlue,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(
              _currentRankings.isEmpty
                  ? 'NO RACE RESULTS TO CERTIFY'
                  : 'GENERATE WINNER CERTIFICATES (PDF)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: _currentRankings.isEmpty
                ? null
                : () async {
                    final winner = _currentRankings.first;
                    final refereeName = _authService.currentUser?.displayName ?? 'Chief Referee';
                    final refereeSignature = TimingEngine.generateRefereeSignature(
                      raceId: _currentRace.id,
                      heatId: _currentHeat.id,
                      rankings: _currentRankings,
                      refereeUserId: _authService.currentUser?.uid ?? 'ref_lead_01',
                      refereePin: '482910',
                      signedAt: DateTime.now().toUtc(),
                    );

                    final pdfBytes = await CertificateGenerator.generateAthleteCertificate(
                      event: _currentEvent,
                      race: _currentRace,
                      athlete: winner,
                      refereeName: refereeName,
                      refereeSignatureHash: refereeSignature,
                    );
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Generated ${pdfBytes.length} bytes PDF Certificate for ${winner.participantName}!')),
                      );
                    }
                  },
          ),
        ],
      ),
    );
  }

  Widget _buildHouseRankCard(String rank, String houseName, String points, Color accentColor) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Text(rank, style: TextStyle(fontWeight: FontWeight.bold, color: accentColor, fontSize: 16)),
        title: Text(
          houseName,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(points, style: const TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.emeraldVerified, fontSize: 16)),
      ),
    );
  }

  Widget _buildModuleCard({
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      key: key,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: color.withOpacity(0.15),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11, color: TrueLapColors.textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MaterialBarPageRoute<T> extends MaterialPageRoute<T> {
  MaterialBarPageRoute({required super.builder});
}
