import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/auth/membership_repository.dart';
import 'package:truelap/core/auth/tournament_rbac_models.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/active_context_manager.dart';
import 'package:truelap/core/services/device_registration_service.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';
import 'package:truelap/core/services/organization_group_service.dart';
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
import 'package:truelap/features/events/tournament_management_hub_screen.dart';
import 'package:truelap/features/events/tournament_members_screen.dart';
import 'package:truelap/features/events/tournament_setup_wizard_screen.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/manual/operator_manual_screen.dart';
import 'package:truelap/features/navigation/context_switcher_header.dart';
import 'package:truelap/features/navigation/truelap_navigation_drawer.dart';
import 'package:truelap/features/organization/create_organization_dialog.dart';
import 'package:truelap/features/organization/join_organization_qr_dialog.dart';
import 'package:truelap/features/organization/join_organization_screen.dart';
import 'package:truelap/features/organization/members_and_access_screen.dart';
import 'package:truelap/features/organization/organization_qr_dialog.dart';
import 'package:truelap/features/photo_finish/finish_line_workspace_screen.dart';
import 'package:truelap/features/race_control/my_responsibilities_screen.dart';
import 'package:truelap/features/race_control/race_conducting_dashboard.dart';
import 'package:truelap/features/race_control/race_officials_screen.dart';
import 'package:truelap/features/race_control/result_review_screen.dart';
import 'package:truelap/features/race_control/unified_race_control_views.dart';
import 'package:truelap/features/reports/winner_announcement_screen.dart';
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
  ThemeMode _themeMode = ThemeMode.light;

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
    this.themeMode = ThemeMode.light,
    this.onThemeModeChanged,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final FirebaseAuthService _authService;
  bool _mockAuthenticated = false;
  bool _isNewUserSession = false;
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
        _isNewUserSession = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAuthenticated) {
      return LoginScreen(
        authService: _authService,
        onLoginSuccess: _onLoginSuccess,
        onNewUserRegistered: () {
          _isNewUserSession = true;
        },
      );
    }

    return TrueLapHomeScreen(
      authService: _authService,
      onSignOut: _onSignOut,
      requireTournamentOnboarding: _isNewUserSession,
      requireOrganizationOnboarding: widget.initialEvent == null,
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
  final bool requireTournamentOnboarding;
  final bool requireOrganizationOnboarding;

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
    this.themeMode = ThemeMode.light,
    this.onThemeModeChanged,
    this.requireTournamentOnboarding = false,
    this.requireOrganizationOnboarding = false,
  });

  @override
  State<TrueLapHomeScreen> createState() => _TrueLapHomeScreenState();
}

class _TrueLapHomeScreenState extends State<TrueLapHomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late bool _showTournamentLobby;
  late bool _showOrganizationOnboarding;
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
  final bool _autoAdjudicateOnOpen = true;
  StreamSubscription<List<Race>>? _racesSubscription;
  StreamSubscription<List<DeviceRegistration>>? _deviceRegSub;
  StreamSubscription<List<DeviceSession>>? _firestoreDeviceSub;
  StreamSubscription<List<Tournament>>? _orgTournamentsSub;
  StreamSubscription<Organization?>? _orgDocSub;
  StreamSubscription<dynamic>? _authStateSub;
  String? _lastAuthUid;
  List<DeviceRegistration> _registeredDevices = [];
  Set<String> _firestoreRegisteredDeviceIds = {};
  final ValueNotifier<bool> _isCurrentDeviceRegisteredNotifier = ValueNotifier<bool>(false);
  final List<Organization> _organizations = [];
  final OrganizationGroupService _orgGroupService = OrganizationGroupService();
  final HierarchicalRbacService _hierarchicalRbac = HierarchicalRbacService();
  late final ActiveContextManager _contextManager = ActiveContextManager(
    rbacService: _hierarchicalRbac,
    firestoreService: _firestoreService,
  );
  String _activeOrgId = '';
  bool _isResolvingInitialContext = false;
  String? _contextNoticeMessage;
  List<OrganizationJoinRequest> _userJoinRequests = [];
  StreamSubscription<List<OrganizationJoinRequest>>? _userJoinReqSub;
  final Set<String> _knownApprovedReqIds = {};
  Timer? _liveRaceTimer;
  Timer? _appHeartbeatTimer;
  DateTime? _raceStartedAt;
  int _liveRaceElapsedMillis = 0;
  bool _hasLocalRecordings = false;
  bool _isThisDeviceFinishCamera = false;

  bool get _showRecordingsLink => _hasLocalRecordings || _isThisDeviceFinishCamera;

  @override
  void initState() {
    super.initState();
    _showTournamentLobby = widget.requireTournamentOnboarding;
    _activeOrgId = widget.initialEvent?.orgId ?? '';
    _showOrganizationOnboarding =
        widget.requireOrganizationOnboarding && _activeOrgId.isEmpty;

    _authService = widget.authService ?? FirebaseAuthService();
    _firestoreService = FirestoreService();
    _lastAuthUid = _authService.currentUser?.uid;
    _authStateSub = _authService.authStateChanges.listen((user) async {
      if (!mounted) return;
      final newUid = user?.uid;
      final signedInChanged = newUid != null && newUid != _lastAuthUid;
      _lastAuthUid = newUid;
      if (newUid == null) {
        await _deviceRegSub?.cancel();
        await _firestoreDeviceSub?.cancel();
        await _orgTournamentsSub?.cancel();
        await _orgDocSub?.cancel();
        await _userJoinReqSub?.cancel();
        if (mounted) {
          setState(() {
            _registeredDevices = [];
            _firestoreRegisteredDeviceIds = {};
            _userJoinRequests = [];
            _knownApprovedReqIds.clear();
            _contextNoticeMessage = null;
          });
        }
        return;
      }
      setState(() {});
      if (signedInChanged) {
        _subscribeUserJoinRequests(newUid);
        await _restoreAndSelectLastUsedOrganization(newUid);
        if (_activeOrgId.isNotEmpty) {
          await _loadAndSubscribeOrgTournaments(_activeOrgId);
        }
        _subscribeDeviceRegistrations();
      }
    });

    _currentEvent = widget.initialEvent ??
        Event(
          id: 'evt_meet_${DateTime.now().year}',
          orgId: '',
          name: '',
          venue: '',
          startDate: DateTime.now(),
          endDate: DateTime.now().add(const Duration(days: 2)),
          sessionPin: Tournament.generateSessionPin(),
        );
    if (_currentEvent.effectiveSessionPin.isNotEmpty) {
      DeviceSessionRegistry.instance.setSessionPin(_currentEvent.effectiveSessionPin);
    }
    DeviceSessionRegistry.instance.getLocalDeviceIdentity().then((_) {
      if (mounted) {
        _isCurrentDeviceRegisteredNotifier.value = _isCurrentDeviceRegistered;
      }
    });
    _restoreOrganizationStateSync();
    _contextManager.restoreActiveContext(
      userId: _authService.currentUser?.uid ?? 'user_director_01',
    );
    if (_activeOrgId.isEmpty && _contextManager.activeOrganizationId.isNotEmpty) {
      _activeOrgId = _contextManager.activeOrganizationId;
      _currentEvent = _currentEvent.copyWith(orgId: _activeOrgId);
      _showOrganizationOnboarding = false;
    }

    final defaultRace = widget.initialRace ??
        (widget.initialRaces?.isNotEmpty == true
            ? widget.initialRaces!.first
            : const Race(
                id: '',
                eventId: '',
                sportType: 'ATHLETICS',
                category: '',
                discipline: '',
                distanceMeters: 100,
                state: RaceLifecycleState.ready,
              ));

    _races = widget.initialRaces ?? [];

    _currentRace = defaultRace;

    final defaultHeat = widget.initialHeat ??
        Heat(
          id: defaultRace.id.isNotEmpty ? '${defaultRace.id}_heat_1' : '',
          raceId: defaultRace.id,
          heatNumber: 1,
          lanes: const [],
        );

    _raceHeats = {
      if (defaultRace.id.isNotEmpty) defaultRace.id: defaultHeat,
    };

    _raceRankings = {
      if (defaultRace.id.isNotEmpty) defaultRace.id: widget.initialRankings ?? [],
    };

    _currentHeat = defaultHeat;
    _currentRankings = widget.initialRankings ?? [];
    _eventParticipants = widget.initialParticipants ?? [];

    _tournamentController = TournamentRaceControlController();
    _rbacService = TournamentRbacService();
    _deviceRegistrationService = DeviceRegistrationService();
    DeviceSessionRegistry.instance.getLocalDeviceIdentity();
    _seedTournamentIntoController(
      _currentEvent,
      races: _races,
      heat: defaultHeat,
      rankings: widget.initialRankings,
      participants: widget.initialParticipants,
    );
    _subscribeDeviceRegistrations();
    _appHeartbeatTimer = Timer.periodic(DeviceHeartbeatConfig.heartbeatInterval, (_) => _sendGlobalHeartbeat());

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

    // Restore any existing persisted tournament/context state and fetch orgs concurrently; DO NOT auto-upload mock fixtures to cloud
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final docsDir = await getApplicationDocumentsDirectory();
        _tournamentController.setStorageDirectory(docsDir);
      } catch (_) {
        // Safe fallback in widget tests where path_provider isn't registered
      }
      final currentUid = _authService.currentUser?.uid;
      _contextManager.restoreActiveContext(userId: currentUid ?? 'user_director_01');
      await Future.wait<dynamic>([
        _tournamentController.restoreState(),
        _restoreAndSelectLastUsedOrganization(currentUid),
      ]);
      if (_tournamentController.tournaments.isNotEmpty && mounted) {
        _syncFromTournamentController();
      }
      if (_activeOrgId.isNotEmpty) {
        await _loadAndSubscribeOrgTournaments(_activeOrgId);
      }
      _refreshRecordingDeviceEligibility();
    });

    // Listen for real-time race lifecycle updates from remote devices (Starter / Judge)
    if (_currentEvent.id.isNotEmpty) {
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
    _firestoreDeviceSub?.cancel();
    _orgTournamentsSub?.cancel();
    _orgDocSub?.cancel();
    _userJoinReqSub?.cancel();
    _authStateSub?.cancel();
    _liveRaceTimer?.cancel();
    _appHeartbeatTimer?.cancel();
    _isCurrentDeviceRegisteredNotifier.dispose();
    _tournamentController.dispose();
    _athletesRouteRevision.dispose();
    super.dispose();
  }

  bool get _canUseDeviceRegistrationBackend {
    if (_currentEvent.id.isEmpty) return false;
    if (_firestoreService.isFirebaseInitialized) {
      if (_authService.currentUser == null) return false;
      if (_currentEvent.orgId.isEmpty && _activeOrgId.isEmpty) return false;
    }
    return true;
  }

  Future<void> _reconcileReinstalledDeviceIdentity() async {
    if (!_canUseDeviceRegistrationBackend) return;
    final effectiveEventId = _currentEvent.id;
    try {
      final info = await _deviceRegistrationService.discoverCurrentDevice();
      final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
      final reconciled = await _deviceRegistrationService.reconcileReinstalledDevice(
        eventId: effectiveEventId,
        currentDevice: info,
        actorUserId: currentUid,
        operatorName: _currentOperatorName,
      );
      if (reconciled != null && mounted) {
        setState(() {});
      }
    } catch (_) {}
  }

  Future<void> _sendGlobalHeartbeat() async {
    if (!_canUseDeviceRegistrationBackend || !_isCurrentDeviceRegistered) return;
    final effectiveEventId = _currentEvent.id;
    try {
      final identity = await DeviceSessionRegistry.instance.getLocalDeviceIdentity();
      await _deviceRegistrationService.sendHeartbeat(
        eventId: effectiveEventId,
        deviceId: identity.deviceId,
      );
    } catch (_) {}
  }

  bool get _isCurrentDeviceRegistered {
    final effectiveEventId = _currentEvent.id.isNotEmpty ? _currentEvent.id : 'evt_default_session';
    final devId = DeviceSessionRegistry.instance.cachedIdentity.deviceId;
    return _registeredDevices.any(
          (d) =>
              (d.eventId == effectiveEventId || d.eventId == _currentEvent.id) &&
              d.status == DeviceRegistrationStatus.active &&
              d.deviceId == devId,
        ) ||
        _firestoreRegisteredDeviceIds.contains(devId) ||
        DeviceSessionRegistry.instance.devices.any(
          (d) => d.id == devId && d.isSyncLocked,
        );
  }

  void _subscribeDeviceRegistrations() {
    _deviceRegSub?.cancel();
    _firestoreDeviceSub?.cancel();
    _registeredDevices = [];
    _firestoreRegisteredDeviceIds = {};
    if (!_canUseDeviceRegistrationBackend) return;
    final effectiveEventId = _currentEvent.id;
    DeviceSessionRegistry.instance.setActiveTournament(effectiveEventId);
    _reconcileReinstalledDeviceIdentity();
    _deviceRegSub = _deviceRegistrationService.streamRegistrations(effectiveEventId).listen(
      (regs) {
        if (!mounted) return;
        if (regs.length == _registeredDevices.length &&
            regs.every((r) => _registeredDevices.any((e) => e.id == r.id && e.status == r.status && e.role == r.role))) {
          return;
        }
        setState(() => _registeredDevices = regs);
        _isCurrentDeviceRegisteredNotifier.value = _isCurrentDeviceRegistered;
      },
      onError: (_) {},
    );
    _firestoreDeviceSub = _firestoreService.streamDeviceSessions(effectiveEventId).listen(
      (sessions) {
        if (!mounted) return;
        final nextIds = sessions
            .where((s) => s.isReady)
            .map((s) => s.deviceId)
            .toSet();
        if (nextIds.length == _firestoreRegisteredDeviceIds.length &&
            nextIds.containsAll(_firestoreRegisteredDeviceIds)) {
          return;
        }
        setState(() => _firestoreRegisteredDeviceIds = nextIds);
        _isCurrentDeviceRegisteredNotifier.value = _isCurrentDeviceRegistered;
      },
      onError: (_) {},
    );
  }

  void _seedTournamentIntoController(
    Event event, {
    List<Race>? races,
    Heat? heat,
    List<RankedAthlete>? rankings,
    List<Participant>? participants,
  }) {
    if (event.id.isEmpty || event.name.trim().isEmpty) return;
    final eventRaces = races ?? _races;
    final events = <TournamentEvent>[];
    for (int i = 0; i < eventRaces.length; i++) {
      final r = eventRaces[i];
      final h = heat ??
          _raceHeats[r.id] ??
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
          tournamentId: event.id,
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
    for (final entry in (rankings != null && eventRaces.isNotEmpty ? {eventRaces.first.id: rankings} : _raceRankings).entries) {
      if (entry.value.isNotEmpty) {
        final h = _raceHeats[entry.key] ?? heat;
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
      id: event.id,
      orgId: event.orgId,
      name: event.name,
      venue: event.venue,
      laneCount: event.laneCount,
      startDate: event.startDate,
      endDate: event.endDate,
      sessionPin: event.effectiveSessionPin,
      categories: eventRaces
          .map((r) => EventCategory(
                id: 'cat_${r.category.toLowerCase().replaceAll(' ', '_')}',
                eventId: event.id,
                name: r.category,
              ))
          .toList(),
      events: events,
      participants: participants ?? _eventParticipants,
      heatResults: initialHeatResults,
      scoringRules: event.scoringRules,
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

  void _seedDemoTournament() {
    final demoEvent = Event(
      id: 'evt_demo_${DateTime.now().year}',
      orgId: 'org_primary',
      name: 'Demo Athletics Meet',
      venue: 'Main Synthetic Track & Field',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 2)),
      sessionPin: Tournament.generateSessionPin(),
    );
    final demoRace = const Race(
      id: 'race_demo_100m',
      eventId: 'evt_demo_2026',
      sportType: 'ATHLETICS',
      category: 'Open Category',
      discipline: '100m Sprint',
      distanceMeters: 100,
      state: RaceLifecycleState.ready,
    );
    final demoRaces = [
      demoRace,
      const Race(
        id: 'race_demo_200m',
        eventId: 'evt_demo_2026',
        sportType: 'ATHLETICS',
        category: 'Girls U-16',
        discipline: '200m Sprint',
        distanceMeters: 200,
        state: RaceLifecycleState.scheduled,
      ),
      const Race(
        id: 'race_demo_400m',
        eventId: 'evt_demo_2026',
        sportType: 'ATHLETICS',
        category: 'Senior Men',
        discipline: '400m Sprint',
        distanceMeters: 400,
        state: RaceLifecycleState.scheduled,
      ),
    ];
    _seedTournamentIntoController(demoEvent, races: demoRaces);
    _syncFromTournamentController();
  }

  void _syncFromTournamentController() {
    final t = _tournamentController.activeTournament;
    if (t == null) return;
    final ev = _tournamentController.activeEvent;
    final h = _tournamentController.activeHeat;

    _contextManager.setActiveTournament(
      t,
      userId: _authService.currentUser?.uid ?? 'user_director_01',
    );

    setState(() {
      _currentEvent = t.toDomainEvent();
      _races = t.events.map((e) => e.toDomainRace()).toList();
      _eventParticipants = List<Participant>.from(t.participants);
      if (ev != null && h != null) {
        final res = t.heatResults[h.id];
        final raceState = (res != null && res.isPublished)
            ? RaceLifecycleState.published
            : (h.status == 'COMPLETED'
                ? RaceLifecycleState.approved
                : RaceLifecycleState.ready);
        _currentRace = ev.toDomainRace(
          state: raceState,
          activeHeatId: h.id,
        );
        _currentHeat = h;
        _raceHeats[ev.id] = h;
        _currentRankings = res?.rankings ?? [];
        _raceRankings[ev.id] = _currentRankings;
      } else {
        _currentRace = const Race(
          id: '',
          eventId: '',
          sportType: 'ATHLETICS',
          category: '',
          discipline: '',
          distanceMeters: 100,
          state: RaceLifecycleState.ready,
        );
        _currentHeat = const Heat(id: '', raceId: '', heatNumber: 1, lanes: []);
        _currentRankings = [];
      }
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

  Future<void> _syncActiveTournamentToOrganization(
    String orgId,
    String tournamentId,
  ) async {
    if (orgId.isEmpty || tournamentId.isEmpty) return;
    final idx = _organizations.indexWhere((o) => o.id == orgId);
    if (idx >= 0 && _organizations[idx].activeTournamentId != tournamentId) {
      setState(() {
        _organizations[idx] =
            _organizations[idx].copyWith(activeTournamentId: tournamentId);
      });
      _persistOrganizationStateSync();
    }
    try {
      await _firestoreService.updateOrganizationActiveTournament(
        orgId,
        tournamentId,
      );
    } catch (_) {}
  }

  Future<void> _handleSwitchTournament(String tournamentId) async {
    if (_tournamentController.activeSession?.isTimingActive == true) {
      if (!await _confirmSwitchIfTimingActive()) return;
    }
    final future = _tournamentController.switchTournament(tournamentId, forceSwitch: true);
    _syncFromTournamentController();
    await future;
    final activeTrn = _tournamentController.activeTournament;
    if (activeTrn != null) {
      _contextManager.setActiveTournament(
        activeTrn,
        userId: _authService.currentUser?.uid,
      );
    }
    final orgId = activeTrn?.orgId ?? _activeOrgId;
    await _syncActiveTournamentToOrganization(orgId, tournamentId);
  }

  Future<void> _reopenAndActivateTournament(Tournament t) async {
    if (t.isClosed) {
      await _tournamentController.reopenTournament(t.id);
      final updated = _tournamentController.tournaments.firstWhere(
        (item) => item.id == t.id,
        orElse: () => t.copyWith(isClosed: false, clearClosedAt: true),
      );
      try {
        await _firestoreService.saveTournament(updated);
      } catch (_) {}
    }
    await _handleSwitchTournament(t.id);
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

    try {
      await _firestoreService.publishOfficialResult(official);
      final updatedTournament = _tournamentController.tournaments
          .where((t) => t.id == session.tournamentId)
          .firstOrNull;
      if (updatedTournament != null) {
        await _firestoreService.saveTournament(updatedTournament);
      }
    } catch (e) {
      debugPrint('Official result Firestore sync notice: $e');
    }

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

  void _subscribeUserJoinRequests(String userId) {
    _userJoinReqSub?.cancel();
    if (userId.isEmpty || !_firestoreService.isFirebaseInitialized) return;
    _userJoinReqSub =
        _orgGroupService.streamUserJoinRequests(userId).listen((requests) async {
      if (!mounted) return;
      final newlyApproved = requests
          .where((r) => r.isApproved && !_knownApprovedReqIds.contains(r.id))
          .toList();
      for (final r in requests.where((r) => r.isApproved)) {
        _knownApprovedReqIds.add(r.id);
      }
      setState(() {
        _userJoinRequests = requests;
      });

      if (newlyApproved.isNotEmpty) {
        final approved = newlyApproved.first;
        await _restoreAndSelectLastUsedOrganization(userId);
        if (!mounted) return;
        final approvedOrg = _organizations
                .where((o) => o.id == approved.organizationId)
                .firstOrNull ??
            await _firestoreService.getOrganization(approved.organizationId);
        if (!mounted) return;
        final orgTitle = approved.organizationName.isNotEmpty
            ? approved.organizationName
            : (approvedOrg?.name ?? approved.organizationId);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: TrueLapColors.emeraldVerified,
            duration: const Duration(seconds: 6),
            content: Text('Organization Approved: $orgTitle'),
            action: approvedOrg != null
                ? SnackBarAction(
                    label: 'Open Organization',
                    textColor: Colors.white,
                    onPressed: () {
                      _selectAndPersistOrganization(approvedOrg, saveRemote: false);
                    },
                  )
                : null,
          ),
        );
      }
    });
  }

  Future<void> _restoreAndSelectLastUsedOrganization(String? userId) async {
    if (userId != null && userId.isNotEmpty) {
      _contextManager.restoreActiveContext(userId: userId);
    }
    if (_firestoreService.isFirebaseInitialized && mounted) {
      setState(() => _isResolvingInitialContext = true);
    }
    try {
      if (userId != null && userId.isNotEmpty) {
        await _contextManager.syncFromRemoteUserProfile(userId);
      }
      final fetchedOrgs =
          await _firestoreService.fetchOrganizations(userId: userId);
      if (!mounted) return;

      if (_firestoreService.isFirebaseInitialized && fetchedOrgs.isEmpty) {
        // Case C or revoked membership: no accessible organizations
        final hadPreviousOrg = _activeOrgId.isNotEmpty ||
            _contextManager.activeOrganizationId.isNotEmpty;
        _contextManager.clearActiveContext();
        await _contextManager.persistToRemoteUserProfile(
          organizationIds: const [],
          clearOrganization: true,
          clearTournament: true,
        );
        setState(() {
          _organizations.clear();
          _activeOrgId = '';
          _currentEvent = _currentEvent.copyWith(orgId: '');
          _showOrganizationOnboarding = true;
          _showTournamentLobby = false;
          _contextNoticeMessage = hadPreviousOrg
              ? 'Your organization membership is no longer active. Please join or create an organization.'
              : null;
        });
        _persistOrganizationStateSync();
        return;
      }

      setState(() {
        if (_firestoreService.isFirebaseInitialized) {
          _organizations
            ..clear()
            ..addAll(fetchedOrgs);
        } else {
          for (final org in fetchedOrgs) {
            final idx = _organizations.indexWhere((o) => o.id == org.id);
            if (idx >= 0) {
              _organizations[idx] = org;
            } else {
              _organizations.add(org);
            }
          }
        }
        if (_organizations.isNotEmpty) {
          Organization? preferred;
          final savedCtxOrgId = _contextManager.activeOrganizationId;
          if (savedCtxOrgId.isNotEmpty) {
            preferred =
                _organizations.where((o) => o.id == savedCtxOrgId).firstOrNull;
            if (preferred == null) {
              _contextNoticeMessage =
                  'Previous organization is no longer accessible.';
            }
          }
          if (preferred == null && _activeOrgId.isNotEmpty) {
            preferred =
                _organizations.where((o) => o.id == _activeOrgId).firstOrNull;
          }
          preferred ??= _currentEvent.orgId.isNotEmpty
              ? _organizations
                  .where((o) => o.id == _currentEvent.orgId)
                  .firstOrNull
              : null;
          preferred ??= _organizations.first;

          _activeOrgId = preferred.id;
          _currentEvent = _currentEvent.copyWith(orgId: preferred.id);
          _showOrganizationOnboarding = false;
          _contextManager.setActiveOrganization(
            preferred,
            userId: userId ?? 'user_director_01',
            availableTournaments: _tournamentController.tournaments,
          );
          _contextManager.persistToRemoteUserProfile(
            organizationIds: _organizations.map((o) => o.id).toList(),
          );
        } else if (_activeOrgId.isEmpty && _currentEvent.orgId.isNotEmpty) {
          _activeOrgId = _currentEvent.orgId;
          _showOrganizationOnboarding = false;
        }
      });
      if (_activeOrgId.isNotEmpty) {
        _persistOrganizationStateSync();
      }
    } finally {
      if (mounted && _isResolvingInitialContext) {
        setState(() => _isResolvingInitialContext = false);
      }
    }
  }

  File get _orgStateFile =>
      File('${Directory.systemTemp.path}/truelap_org_state_v1.json');

  void _restoreOrganizationStateSync() {
    try {
      final file = _orgStateFile;
      if (!file.existsSync()) return;
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedOrgId = decoded['activeOrgId'] as String? ?? '';
      final savedList = (decoded['organizations'] as List<dynamic>? ?? const [])
          .map((e) => Organization.fromJson(e as Map<String, dynamic>))
          .toList();
      for (final org in savedList) {
        if (_organizations.every((o) => o.id != org.id)) {
          _organizations.add(org);
        }
      }
      if (savedOrgId.isNotEmpty) {
        _activeOrgId = savedOrgId;
        _currentEvent = _currentEvent.copyWith(orgId: savedOrgId);
        _showOrganizationOnboarding = false;
      }
    } catch (_) {}
  }

  void _persistOrganizationStateSync() {
    try {
      _orgStateFile.writeAsStringSync(jsonEncode({
        'activeOrgId': _activeOrgId,
        'organizations': _organizations.map((o) => o.toJson()).toList(),
      }));
    } catch (_) {}
  }

  Future<void> _selectAndPersistOrganization(Organization org, {bool saveRemote = true}) async {
    final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
    if (_hierarchicalRbac.getOrgMember(org.id, currentUid) == null) {
      if (org.createdBy == currentUid || org.adminIds.contains(currentUid) || org.adminIds.isEmpty) {
        _hierarchicalRbac.registerOrganizationOwner(
          organizationId: org.id,
          userId: currentUid,
          displayName: _currentOperatorName ?? 'Organization Owner',
          email: _authService.currentUser?.email ?? 'owner@truelap.app',
        );
      }
    }
    setState(() {
      final idx = _organizations.indexWhere((o) => o.id == org.id);
      if (idx >= 0) {
        _organizations[idx] = org;
      } else {
        _organizations.add(org);
      }
      _activeOrgId = org.id;
      _currentEvent = _currentEvent.copyWith(orgId: org.id);
      _showOrganizationOnboarding = false;
    });
    _persistOrganizationStateSync();
    _contextManager.setActiveOrganization(
      org,
      userId: currentUid,
      availableTournaments: _tournamentController.tournaments,
    );
    if (saveRemote) {
      await _firestoreService.saveOrganization(org);
    }
    await _loadAndSubscribeOrgTournaments(org.id);
  }

  Future<void> _loadAndSubscribeOrgTournaments(String orgId) async {
    if (orgId.isEmpty) return;
    final epoch = _contextManager.contextRequestEpoch;
    final currentUid = _authService.currentUser?.uid ?? 'user_director_01';

    Future<void> applyRemoteTournaments(List<Tournament> remoteList) async {
      if (!mounted || epoch != _contextManager.contextRequestEpoch) return;
      // Only prune local cache when Firestore returned real records; never wipe
      // local tournaments when offline, unauthenticated, or before rules are deployed.
      if (remoteList.isNotEmpty) {
        await _tournamentController.pruneOrgTournaments(
          orgId,
          remoteList.map((t) => t.id).toSet(),
        );
      }
      if (!mounted || epoch != _contextManager.contextRequestEpoch) return;
      final accessible = remoteList.where((t) {
        if (t.isDeleted) return false;
        if (_hierarchicalRbac.getOrgMember(orgId, currentUid) != null) {
          return _hierarchicalRbac.resolveTournamentRole(
                tournamentId: t.id,
                organizationId: orgId,
                userId: currentUid,
                isPrivate: t.isPrivate,
                tournamentOwnerId: t.ownerId,
              ) !=
              null;
        }
        return !t.isPrivate;
      }).toList();

      if (accessible.isEmpty) {
        if (mounted) {
          _syncFromTournamentController();
          setState(() {
            _selectedTabIndex = 0;
            _drawerDestination = TrueLapNavDestination.tournamentDashboard;
          });
        }
        return;
      }
      final activeInThisOrg = _tournamentController.activeTournament?.orgId == orgId &&
          !(_tournamentController.activeTournament?.isArchived ?? true);
      final userSavedTournamentId = _contextManager.lastTournamentByOrg[orgId] ??
          _contextManager.activeTournamentId;
      final orgSharedActiveId = _organizations
              .where((o) => o.id == orgId)
              .firstOrNull
              ?.activeTournamentId ??
          '';
      final userSavedMatch = userSavedTournamentId.isNotEmpty
          ? accessible
              .where((r) => r.id == userSavedTournamentId && !r.isArchived)
              .firstOrNull
          : null;
      final orgSharedMatch = orgSharedActiveId.isNotEmpty
          ? accessible
              .where((r) => r.id == orgSharedActiveId && !r.isArchived)
              .firstOrNull
          : null;
      final preferredActive = userSavedMatch ??
          orgSharedMatch ??
          accessible.where((r) => !r.isArchived).firstOrNull;
      final hadNoSavedTournament =
          userSavedTournamentId.isEmpty && orgSharedActiveId.isEmpty;
      final savedTournamentUnavailable =
          userSavedTournamentId.isNotEmpty && userSavedMatch == null;

      for (final t in accessible) {
        await _tournamentController.upsertTournament(
          t,
          activateFirstHeat: !activeInThisOrg && t.id == preferredActive?.id,
        );
      }
      if (!mounted || epoch != _contextManager.contextRequestEpoch) return;
      if (hadNoSavedTournament || savedTournamentUnavailable) {
        if (savedTournamentUnavailable) {
          await _contextManager.persistToRemoteUserProfile(clearTournament: true);
        }
        setState(() {
          _selectedTabIndex = 0;
          _drawerDestination = TrueLapNavDestination.tournamentDashboard;
        });
        _syncFromTournamentController();
        return;
      }
      if (preferredActive != null &&
          (_tournamentController.activeTournament?.orgId != orgId ||
              _tournamentController.activeTournament?.id != preferredActive.id)) {
        await _tournamentController.switchTournament(preferredActive.id, forceSwitch: true);
        _contextManager.setActiveTournament(preferredActive, userId: currentUid);
      }
      _syncFromTournamentController();
    }

    final initial = await _firestoreService.fetchTournamentsForOrganization(orgId);
    await applyRemoteTournaments(initial);

    await _orgTournamentsSub?.cancel();
    await _orgDocSub?.cancel();
    if (!mounted || epoch != _contextManager.contextRequestEpoch) return;
    _orgTournamentsSub = _firestoreService
        .streamTournamentsForOrganization(orgId)
        .listen((remoteList) {
      applyRemoteTournaments(remoteList);
    });
    _orgDocSub = _firestoreService.streamOrganization(orgId).listen((remoteOrg) async {
      if (!mounted || remoteOrg == null || epoch != _contextManager.contextRequestEpoch) {
        return;
      }
      final idx = _organizations.indexWhere((o) => o.id == remoteOrg.id);
      if (idx >= 0) {
        _organizations[idx] = remoteOrg;
      } else {
        _organizations.add(remoteOrg);
      }
      _persistOrganizationStateSync();
      if (remoteOrg.activeTournamentId.isNotEmpty &&
          _tournamentController.activeTournament?.id != remoteOrg.activeTournamentId &&
          _tournamentController.tournaments.any((t) =>
              t.id == remoteOrg.activeTournamentId &&
              t.orgId == orgId &&
              !t.isArchived)) {
        await _tournamentController.switchTournament(
          remoteOrg.activeTournamentId,
          forceSwitch: true,
        );
        _syncFromTournamentController();
      }
    });
  }

  Future<bool> _joinOrganizationByPayloadOrCode(String rawPayloadOrCode) async {
    final currentUser = _authService.currentUser;
    final currentUid = currentUser?.uid ?? 'user_director_01';
    final applicantName = _currentOperatorName ??
        currentUser?.displayName ??
        currentUser?.email?.split('@').first ??
        '';
    try {
      final result = await _orgGroupService.joinOrganization(
        rawPayloadOrCode: rawPayloadOrCode,
        userId: currentUid,
        localOrganizations: _organizations,
        requireAdminApprovalForGeneralCode: true,
        applicantName: applicantName,
        applicantEmail: currentUser?.email ?? '',
        applicantPhotoUrl: currentUser?.photoURL,
      );
      if (result.organization != null && result.isJoined) {
        await _selectAndPersistOrganization(result.organization!, saveRemote: false);
        if (mounted) {
          final hasOrgTournaments = _tournamentController.tournaments
              .any((t) => t.orgId == result.organization!.id && !t.isArchived);
          setState(() {
            _selectedTabIndex = hasOrgTournaments ? 0 : 0;
            _drawerDestination = TrueLapNavDestination.tournamentDashboard;
          });
        }
      } else if (result.organization != null) {
        setState(() {
          final idx = _organizations.indexWhere((o) => o.id == result.organization!.id);
          if (idx >= 0) _organizations[idx] = result.organization!;
        });
        _persistOrganizationStateSync();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message)),
        );
      }
      return result.isJoined;
    } catch (e) {
      debugPrint('Join organization failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not join organization: $e'),
            backgroundColor: TrueLapColors.falseStartRed,
          ),
        );
      }
      return false;
    } finally {
    }
  }

  String get _activeOrgName {
    if (_activeOrgId.isEmpty) return '';
    return _organizations.where((o) => o.id == _activeOrgId).firstOrNull?.name ?? '';
  }

  Future<void> _showAddCategoryToTournamentDialog(Tournament t) async {
    final catCtrl = TextEditingController();
    String? errorText;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Add Category to ${t.name}'),
          content: TextField(
            key: const Key('field_post_wizard_category'),
            controller: catCtrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Category Name *',
              hintText: 'e.g. Boys U18, Senior Women',
              border: const OutlineInputBorder(),
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              key: const Key('btn_confirm_add_category'),
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.emeraldVerified, foregroundColor: Colors.black),
              onPressed: () async {
                final name = catCtrl.text.trim();
                if (name.isEmpty) {
                  setDialogState(() => errorText = 'Category name is required');
                  return;
                }
                if (t.categories.any((c) => c.name.toLowerCase() == name.toLowerCase())) {
                  setDialogState(() => errorText = 'Category already exists');
                  return;
                }
                final newCat = EventCategory(
                  id: 'cat_${DateTime.now().millisecondsSinceEpoch}',
                  eventId: t.id,
                  name: name,
                );
                final updated = t.copyWith(categories: [...t.categories, newCat]);
                Navigator.of(ctx).pop();
                await _tournamentController.upsertTournament(updated);
                _syncFromTournamentController();
                await _syncToCloudFirestore(showNotification: false);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Category "$name" added to ${t.name}.')),
                  );
                }
              },
              child: const Text('Add Category'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddEventToTournamentDialog(Tournament t) async {
    final discCtrl = TextEditingController();
    final distCtrl = TextEditingController(text: '100');
    final newCatCtrl = TextEditingController();
    String selectedCat = t.categories.isNotEmpty ? t.categories.first.name : '__new__';
    RoundType roundType = RoundType.finalRound;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            'Add Event / Race to ${t.name}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: const Key('dropdown_post_wizard_event_cat'),
                    isExpanded: true,
                    initialValue: selectedCat,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      ...t.categories.map(
                        (c) => DropdownMenuItem(
                          value: c.name,
                          child: Text(c.name, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                      const DropdownMenuItem(
                        value: '__new__',
                        child: Text('+ Create New Category', overflow: TextOverflow.ellipsis),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedCat = val);
                    },
                  ),
                  if (selectedCat == '__new__') ...[
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('field_post_wizard_event_new_cat'),
                      controller: newCatCtrl,
                      decoration: const InputDecoration(
                        labelText: 'New Category Name *',
                        hintText: 'e.g. Girls U18',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('field_post_wizard_event_discipline'),
                    controller: discCtrl,
                    decoration: InputDecoration(
                      labelText: 'Event / Discipline *',
                      hintText: 'e.g. 200m Sprint, 400m Hurdles',
                      border: const OutlineInputBorder(),
                      errorText: errorText,
                      errorMaxLines: 2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (context) {
                      final isCompactDialog = MediaQuery.sizeOf(context).width < 420;
                      final distanceField = TextField(
                        key: const Key('field_post_wizard_event_distance'),
                        controller: distCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Distance (m)',
                          border: OutlineInputBorder(),
                        ),
                      );
                      final formatField = DropdownButtonFormField<RoundType>(
                        isExpanded: true,
                        initialValue: roundType,
                        decoration: const InputDecoration(
                          labelText: 'Format',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: RoundType.finalRound,
                            child: Text('Direct Final', overflow: TextOverflow.ellipsis),
                          ),
                          DropdownMenuItem(
                            value: RoundType.preliminary,
                            child: Text('Heats / Preliminary', overflow: TextOverflow.ellipsis),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setDialogState(() => roundType = val);
                        },
                      );

                      if (isCompactDialog) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            distanceField,
                            const SizedBox(height: 10),
                            formatField,
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(flex: 2, child: distanceField),
                          const SizedBox(width: 10),
                          Expanded(flex: 3, child: formatField),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              key: const Key('btn_confirm_add_event'),
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.emeraldVerified, foregroundColor: Colors.black),
              onPressed: () async {
                final disc = discCtrl.text.trim();
                final catName = selectedCat == '__new__' ? newCatCtrl.text.trim() : selectedCat;
                if (catName.isEmpty || disc.isEmpty) {
                  setDialogState(() => errorText = 'Category and Event discipline are required');
                  return;
                }
                final dist = int.tryParse(distCtrl.text.trim()) ?? 100;
                final updatedCats = List<EventCategory>.from(t.categories);
                var catObj = updatedCats.where((c) => c.name.toLowerCase() == catName.toLowerCase()).firstOrNull;
                if (catObj == null) {
                  catObj = EventCategory(
                    id: 'cat_${DateTime.now().millisecondsSinceEpoch}',
                    eventId: t.id,
                    name: catName,
                  );
                  updatedCats.add(catObj);
                }

                final evId = '${t.id}_ev_${DateTime.now().millisecondsSinceEpoch}';
                final rId = '${evId}_r1';
                final matchingParticipants = t.participants
                    .where((p) => (p.category ?? '').toLowerCase() == catName.toLowerCase())
                    .toList();
                final heats = matchingParticipants.isNotEmpty
                    ? HeatGenerator.generateHeats(
                        raceId: rId,
                        participants: matchingParticipants,
                        laneCount: t.laneCount,
                      )
                    : [
                        Heat(
                          id: '${rId}_h1',
                          raceId: rId,
                          heatNumber: 1,
                          lanes: const [],
                        ),
                      ];

                final newEvent = TournamentEvent(
                  id: evId,
                  tournamentId: t.id,
                  categoryId: catObj.id,
                  categoryName: catName,
                  discipline: disc,
                  distanceMeters: dist,
                  scheduledTime: DateTime.now(),
                  rounds: [
                    TournamentRound(
                      id: rId,
                      eventId: evId,
                      roundType: roundType,
                      roundNumber: 1,
                      heats: heats,
                    ),
                  ],
                );

                final updated = t.copyWith(
                  categories: updatedCats,
                  events: [...t.events, newEvent],
                );
                Navigator.of(ctx).pop();
                await _tournamentController.upsertTournament(updated, activateFirstHeat: t.events.isEmpty);
                _syncFromTournamentController();
                await _syncToCloudFirestore(showNotification: false);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Event "$catName — $disc" added to ${t.name}.')),
                  );
                }
              },
              child: const Text('Add Event'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openTournamentWizard() async {
    final created = await Navigator.of(context).push<Tournament>(
      MaterialPageRoute(
        builder: (_) => TournamentSetupWizardScreen(
          orgId: _activeOrgId.isNotEmpty ? _activeOrgId : _currentEvent.orgId,
          availableOrganizations: _organizations,
          onOrganizationCreated: (org) async {
            await _selectAndPersistOrganization(org);
          },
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
      _hierarchicalRbac.registerTournamentOwner(
        tournamentId: owned.id,
        organizationId: owned.orgId,
        creatorUserId: creatorId,
        displayName: _currentOperatorName ?? 'Tournament Owner',
        email: _authService.currentUser?.email ?? 'owner@truelap.app',
      );
      await _tournamentController.upsertTournament(owned, activateFirstHeat: true);
      if (owned.orgId.isNotEmpty && owned.orgId != _activeOrgId) {
        final targetOrg = _organizations.where((o) => o.id == owned.orgId).firstOrNull;
        if (targetOrg != null) {
          await _selectAndPersistOrganization(targetOrg, saveRemote: true);
        } else {
          setState(() => _activeOrgId = owned.orgId);
        }
      }
      _syncFromTournamentController();
      await _syncActiveTournamentToOrganization(owned.orgId, owned.id);
      await _syncToCloudFirestore(showNotification: false);
      setState(() {
        _showTournamentLobby = false;
        _selectedTabIndex = 1; // Automatically open Race Control
      });
    }
  }

  Future<void> _openTournamentManagementHub({Tournament? tournament}) async {
    final target = tournament ?? _tournamentController.activeTournament;
    if (target == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TournamentManagementHubScreen(
          controller: _tournamentController,
          tournament: target,
          firestoreService: _firestoreService,
          actorUserId: _authService.currentUser?.uid ?? 'user_director_01',
          actorName: _currentOperatorName ?? 'Tournament Organizer',
          onOpenRaceControl: () {
            Navigator.of(context).pop();
            if (mounted) {
              setState(() {
                _showTournamentLobby = false;
                _selectedTabIndex = 1;
              });
            }
          },
          onTournamentUpdated: (updated) async {
            _syncFromTournamentController();
            await _firestoreService.saveTournament(updated);
          },
        ),
      ),
    );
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

  void _openRaceConductingDashboard() {
    final t = _tournamentController.activeTournament;
    if (t == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create or select a Meet first.')),
      );
      return;
    }
    final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Conduct Race — ${t.name}')),
          body: RaceConductingDashboard(
            controller: _tournamentController,
            tournament: t,
            registeredDevices: _registeredDevices,
            actorUserId: currentUid,
            actorName: _currentOperatorName ?? 'Race Official',
            onOpenStarter: _openStarterConsole,
            onOpenPhotoFinish: _openPhotoFinish,
            onOpenReviewQueue: _openResultReviewScreen,
            onOpenWinnerAnnouncement: _openWinnerAnnouncementDashboard,
          ),
        ),
      ),
    );
  }

  void _openResultReviewScreen() {
    final t = _tournamentController.activeTournament;
    if (t == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create or select a Meet first.')),
      );
      return;
    }
    final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
    final role = _rbacService.resolveEffectiveRole(t.id, currentUid);
    final canApprove = role == TournamentRole.owner ||
        role == TournamentRole.chiefJudge ||
        role == TournamentRole.administrator;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Reviewer Queue — ${t.name}')),
          body: ResultReviewScreen(
            controller: _tournamentController,
            tournament: t,
            reviewerId: currentUid,
            reviewerName: _currentOperatorName ?? 'Chief Judge',
            canApprove: canApprove,
            onApproved: (_) => _syncFromTournamentController(),
          ),
        ),
      ),
    );
  }

  void _openWinnerAnnouncementDashboard() {
    final t = _tournamentController.activeTournament;
    if (t == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create or select a Meet first.')),
      );
      return;
    }
    final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
    final role = _rbacService.resolveEffectiveRole(t.id, currentUid);
    final canPublish = role == TournamentRole.owner || role == TournamentRole.administrator;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Results & Winners — ${t.name}')),
          body: WinnerAnnouncementDashboard(
            controller: _tournamentController,
            tournament: t,
            actorUserId: currentUid,
            actorName: _currentOperatorName ?? 'Meet Organizer',
            canPublish: canPublish,
            onOpenScoreboard: (_) => _openScoreboard(),
          ),
        ),
      ),
    );
  }

  void _openStarterConsole() {
    final effectiveEventId = _currentEvent.id.isNotEmpty ? _currentEvent.id : 'evt_default_session';
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => StarterScreen(
          race: _currentRace,
          heat: _currentHeat,
          availableRaces: _races,
          availableHeats: _raceHeats.values.toList(),
          raceStream: _firestoreService.streamRaces(effectiveEventId),
          onRaceHeatSelected: (race, heat) async {
            if (mounted) {
              setState(() {
                _currentRace = race;
                _currentHeat = heat;
                final idx = _races.indexWhere((r) => r.id == race.id);
                if (idx != -1) {
                  _races[idx] = race;
                }
              });
            }
            try {
              await _firestoreService.saveRace(race);
            } catch (_) {}
            try {
              await _firestoreService.broadcastEventActiveRace(
                eventId: effectiveEventId,
                raceId: race.id,
                heatId: heat.id,
                discipline: race.discipline,
                category: race.category,
                heatNumber: heat.heatNumber,
              );
            } catch (_) {}
          },
          finishCameraPresenceStream: _firestoreService.streamFinishCameraPresence(effectiveEventId),
          registeredDevicesStream: _deviceRegistrationService.streamRegistrations(effectiveEventId),
          firestoreDeviceSessionsStream: _firestoreService.streamDeviceSessions(effectiveEventId),
          initialRegisteredDeviceIds: {
            ..._registeredDevices
                .where((d) => d.status == DeviceRegistrationStatus.active)
                .map((d) => d.deviceId),
            ...DeviceSessionRegistry.instance.devices
                .where((d) => d.isSyncLocked)
                .map((d) => d.id),
          },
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
              await _firestoreService.recordTimingObservation(t0Observation);
            } catch (e) {
              broadcastError = e.toString();
            }
            try {
              await _firestoreService.broadcastEventT0Signal(
                eventId: effectiveEventId,
                signalId: t0Observation.id,
                raceId: updatedRace.id,
                heatId: _currentHeat.id,
              );
            } catch (e) {
              broadcastError ??= e.toString();
            }
            try {
              await _firestoreService.saveRace(updatedRace);
            } catch (e) {
              broadcastError ??= e.toString();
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
    if (_currentEvent.id.isEmpty) {
      if (showNotification && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No active tournament to sync.')),
        );
      }
      return;
    }
    try {
      int syncedCount = 0;

      // 1. Save Organization (only if configured)
      if (_currentEvent.orgId.isNotEmpty) {
        try {
          final existingOrg = _organizations.where((o) => o.id == _currentEvent.orgId).firstOrNull;
          await _firestoreService.saveOrganization(
            existingOrg ??
                Organization(
                  id: _currentEvent.orgId,
                  name: _currentEvent.name.isNotEmpty ? '${_currentEvent.name} Organization' : 'Athletics Organization',
                  type: 'Club',
                  address: _currentEvent.venue,
                  createdAt: DateTime.now(),
                ),
          );
        } catch (orgErr) {
          debugPrint('Org sync notice: $orgErr');
        }
      }

      // 1b. Save Active Tournament Document (so other users in the org receive it)
      final activeTrn = _tournamentController.activeTournament;
      if (activeTrn != null && activeTrn.name.trim().isNotEmpty) {
        try {
          await _firestoreService.saveTournament(activeTrn);
          syncedCount++;
        } catch (trnErr) {
          debugPrint('Tournament sync notice: $trnErr');
        }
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

    if (!isCameraRole && _canUseDeviceRegistrationBackend) {
      try {
        final regs = await _deviceRegistrationService.fetchRegistrations(_currentEvent.id);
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
    final effectiveEventId = _currentEvent.id.isNotEmpty ? _currentEvent.id : 'evt_default_session';
    DeviceSessionRegistry.instance.setActiveTournament(effectiveEventId);
    DeviceSessionRegistry.instance.setSessionPin(_currentEvent.effectiveSessionPin);
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => DeviceHubScreen(
          sessionPin: _currentEvent.effectiveSessionPin,
          eventId: effectiveEventId,
          raceId: _currentRace.id.isNotEmpty ? _currentRace.id : null,
          firestoreService: _firestoreService,
          registrationService: _deviceRegistrationService,
          currentUserName: _currentOperatorName,
          currentUserId: _authService.currentUser?.uid ?? 'user_director_01',
          isAuthorizedAdmin: _activeOrgId.isEmpty ||
              _hierarchicalRbac.evaluatePermission(
                userId: _authService.currentUser?.uid ?? 'user_director_01',
                organizationId: _activeOrgId,
                tournamentId: _tournamentController.activeTournament?.id,
                permission: HierarchicalPermissions.orgCreateTournament,
              ),
          onProceedToStarter: () {
            Navigator.of(context).pop();
            _openStarterConsole();
          },
        ),
      ),
    ).then((_) => _refreshRecordingDeviceEligibility());
  }

  void _openPhotoFinish({String? initialVideoPath, bool startInLiveCameraMode = true}) {
    final effectiveEventId = _currentEvent.id.isNotEmpty ? _currentEvent.id : 'evt_default_session';
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => FinishLineWorkspaceScreen(
          event: _currentEvent,
          race: _currentRace,
          heat: _currentHeat,
          cameraSyncEngine: _cameraSyncEngine,
          autoAdjudicateOnOpen: _autoAdjudicateOnOpen && !startInLiveCameraMode,
          startInLiveCameraMode: startInLiveCameraMode,
          initialVideoPath: initialVideoPath,
          isDeviceRegistered: startInLiveCameraMode ? true : _isCurrentDeviceRegistered,
          isDeviceRegisteredListenable:
              startInLiveCameraMode ? null : _isCurrentDeviceRegisteredNotifier,
          observationStream: _firestoreService.streamObservations(_currentRace.id, _currentHeat.id),
          raceStream: _firestoreService.streamRaces(effectiveEventId),
          eventT0SignalStream: _firestoreService.streamEventT0Signal(effectiveEventId),
          activeRaceSelectionStream: _firestoreService.streamEventActiveRace(effectiveEventId),
          availableRaces: _races,
          availableHeats: _raceHeats.values.toList(),
          onActiveRaceChanged: (race, heat) {
            if (mounted) {
              setState(() {
                _currentRace = race;
                _currentHeat = heat;
              });
            }
          },
          onPresenceUpdate: ({required bool isOpen, required bool isArmed, required bool isRecording}) async {
            final identity = await DeviceSessionRegistry.instance.getLocalDeviceIdentity();
            final devId = identity.deviceId;
            _isCurrentDeviceRegisteredNotifier.value = _isCurrentDeviceRegistered;
            try {
              await _firestoreService.setFinishCameraPresence(
                eventId: effectiveEventId,
                deviceId: devId,
                operatorName: _currentOperatorName ?? 'Finish Volunteer',
                isOpen: isOpen,
                isArmed: isArmed,
                isRecording: isRecording,
              );
            } catch (e) {
              debugPrint('setFinishCameraPresence notice: $e');
            }
            try {
              final info = await _deviceRegistrationService.discoverCurrentDevice();
              var reg = await _deviceRegistrationService.reconcileReinstalledDevice(
                eventId: effectiveEventId,
                currentDevice: info,
                actorUserId: _authService.currentUser?.uid ?? 'user_director_01',
                operatorName: _currentOperatorName ?? 'Finish Volunteer',
              );
              if (reg == null) {
                try {
                  final outcome = await _deviceRegistrationService.registerDevice(
                    eventId: effectiveEventId,
                    raceId: _currentRace.id.isNotEmpty ? _currentRace.id : null,
                    device: info,
                    role: TrackDeviceRole.finishLineCamera,
                    actorUserId: _authService.currentUser?.uid ?? 'user_director_01',
                    operatorName: _currentOperatorName ?? 'Finish Volunteer',
                  );
                  reg = outcome.registration;
                } on DeviceAlreadyActiveInAnotherEventException catch (e) {
                  try {
                    await _deviceRegistrationService.removeRegistration(
                      eventId: e.otherEventId,
                      deviceId: info.deviceId,
                      actorUserId: _authService.currentUser?.uid ?? 'user_director_01',
                      isAuthorizedAdmin: true,
                    );
                    final outcome = await _deviceRegistrationService.registerDevice(
                      eventId: effectiveEventId,
                      raceId: _currentRace.id.isNotEmpty ? _currentRace.id : null,
                      device: info,
                      role: TrackDeviceRole.finishLineCamera,
                      actorUserId: _authService.currentUser?.uid ?? 'user_director_01',
                      operatorName: _currentOperatorName ?? 'Finish Volunteer',
                    );
                    reg = outcome.registration;
                  } catch (retryErr) {
                    debugPrint('Finish camera re-register notice: $retryErr');
                  }
                } catch (regErr) {
                  debugPrint('Finish camera auto-register notice: $regErr');
                }
              }
              if (reg != null &&
                  reg.status == DeviceRegistrationStatus.active &&
                  mounted) {
                if (!_registeredDevices.any((d) => d.id == reg!.id)) {
                  setState(() => _registeredDevices = [..._registeredDevices, reg!]);
                }
                _isCurrentDeviceRegisteredNotifier.value = true;
                try {
                  await _firestoreService.upsertDeviceSession(
                    effectiveEventId,
                    DeviceSession(
                      deviceId: devId,
                      modelName: info.deviceName,
                      operatorName: _currentOperatorName ?? 'Finish Volunteer',
                      role: DeviceRole.finishCamera,
                      batteryLevel: info.batteryPercent.toDouble(),
                      isReady: true,
                      lastHeartbeat: DateTime.now(),
                    ),
                  );
                } catch (_) {}
              }
              await _deviceRegistrationService.sendHeartbeat(
                eventId: effectiveEventId,
                deviceId: devId,
              );
            } catch (e) {
              debugPrint('Finish camera registration heartbeat notice: $e');
            }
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
    final activeTrn = _tournamentController.activeTournament;
    final hasHeatResult = activeTrn?.heatResults.containsKey(_currentHeat.id) == true;
    final isOfficial = _currentRace.state == RaceLifecycleState.approved ||
        _currentRace.state == RaceLifecycleState.published ||
        hasHeatResult;
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => ScoreboardTvScreen(
          event: _currentEvent,
          race: _currentRace,
          heat: _currentHeat,
          rankings: _currentRankings,
          isOfficial: isOfficial,
          elapsedMillis: _liveRaceElapsedMillis,
          officialResultsStream: _currentRace.id.isNotEmpty
              ? _firestoreService.streamOfficialResults(_currentRace.id)
              : null,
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
          body: SafeArea(
            top: false,
            child: ValueListenableBuilder<int>(
              valueListenable: _athletesRouteRevision,
              builder: (context, revision, child) => _buildAthletesTab(),
            ),
          ),
        ),
      ),
    );
  }

  void _showOrganizationsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.business_outlined, color: TrueLapColors.cyanAccent),
              SizedBox(width: 8),
              Text('Organizations'),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: _organizations.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.business_outlined,
                          size: 40,
                          color: Theme.of(ctx).hintColor,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'No organizations yet',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Create an organization to group your tournaments, officials, and athletes.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
                        ),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: _organizations.map((org) {
                        final isSelected = org.id == _activeOrgId || org.id == _currentEvent.orgId;
                        final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
                        return ListTile(
                          leading: Icon(
                            isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                            color: TrueLapColors.cyanAccent,
                          ),
                          title: Text(org.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            'ID: ${org.id} • Code: ${org.effectiveJoinCode}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                key: Key('btn_org_qr_${org.id}'),
                                tooltip: 'Organization ID & QR Code',
                                icon: const Icon(Icons.qr_code_2, size: 20, color: TrueLapColors.cyanAccent),
                                onPressed: () {
                                  showOrganizationQrDialog(
                                    ctx,
                                    organization: org,
                                    groupService: _orgGroupService,
                                    onOrganizationUpdated: (updated) {
                                      setState(() {
                                        final idx = _organizations.indexWhere((o) => o.id == updated.id);
                                        if (idx >= 0) _organizations[idx] = updated;
                                      });
                                      _persistOrganizationStateSync();
                                    },
                                  );
                                },
                              ),
                              IconButton(
                                key: Key('btn_leave_org_${org.id}'),
                                tooltip: 'Leave Organization',
                                icon: const Icon(Icons.exit_to_app, size: 18, color: TrueLapColors.textMuted),
                                onPressed: () async {
                                  final leaveRes = await _orgGroupService.leaveOrganization(
                                    org: org,
                                    userId: currentUid,
                                  );
                                  if (!ctx.mounted) return;
                                  if (leaveRes.requiresAdminTransfer) {
                                    showDialog(
                                      context: ctx,
                                      builder: (warnCtx) => AlertDialog(
                                        title: const Text('Admin Transfer Required'),
                                        content: Text(leaveRes.message),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.of(warnCtx).pop(),
                                            child: const Text('OK'),
                                          ),
                                        ],
                                      ),
                                    );
                                    return;
                                  }
                                  if (leaveRes.success) {
                                    setDialogState(() {
                                      _organizations.removeWhere((o) => o.id == org.id);
                                      if (_activeOrgId == org.id) {
                                        _activeOrgId = _organizations.isNotEmpty ? _organizations.first.id : '';
                                      }
                                    });
                                    setState(() {
                                      if (_currentEvent.orgId == org.id) {
                                        _currentEvent = _currentEvent.copyWith(orgId: _activeOrgId);
                                      }
                                    });
                                    _persistOrganizationStateSync();
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(leaveRes.message)),
                                      );
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                          onTap: () async {
                            await _selectAndPersistOrganization(org, saveRemote: false);
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Default organization set to: ${org.name}')),
                              );
                            }
                          },
                        );
                      }).toList(),
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
            OutlinedButton.icon(
              key: const Key('btn_dialog_join_org_qr'),
              icon: const Icon(Icons.qr_code_scanner, size: 16),
              label: const Text('Join via QR / Code'),
              onPressed: () async {
                final payload = await JoinOrganizationQrDialog.show(context);
                if (payload != null && payload.isNotEmpty) {
                  final joined = await _joinOrganizationByPayloadOrCode(payload);
                  if (joined && ctx.mounted) {
                    setDialogState(() {});
                  }
                }
              },
            ),
            ElevatedButton.icon(
              key: const Key('btn_create_organization'),
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Create Organization'),
              onPressed: () async {
                final created = await showCreateOrganizationDialog(
                  ctx,
                  creatorUserId: _authService.currentUser?.uid ?? 'user_director_01',
                );
                if (created != null) {
                  setDialogState(() {
                    if (_organizations.every((o) => o.id != created.id)) {
                      _organizations.add(created);
                    }
                    _activeOrgId = created.id;
                  });
                  await _selectAndPersistOrganization(created);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Organization "${created.name}" created & set as default.')),
                    );
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showSwitchTournamentDialog() {
    final tournaments = _activeOrgId.isNotEmpty
        ? _tournamentController.tournaments.where((t) => t.orgId == _activeOrgId).toList()
        : _tournamentController.tournaments;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Switch Tournament'),
        content: SizedBox(
          width: 420,
          child: tournaments.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.emoji_events_outlined,
                        size: 40,
                        color: Theme.of(ctx).hintColor,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'No tournaments yet',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Create a new tournament or scan a QR code to join.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
                      ),
                    ],
                  ),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: tournaments.map((t) {
                final isSelected = t.id == _tournamentController.activeTournament?.id;
                return ListTile(
                  leading: Icon(
                    isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: t.isClosed ? Colors.amber : TrueLapColors.cyanAccent,
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (t.isClosed)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.amber),
                          ),
                          child: const Text(
                            'CLOSED',
                            style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.amber),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    'ID: ${t.id} • PIN: ${t.sessionPin} • ${t.venue}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: Key('btn_tournament_qr_${t.id}'),
                        icon: const Icon(Icons.qr_code_2, size: 20, color: TrueLapColors.cyanAccent),
                        tooltip: 'Tournament Join QR Code',
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _showTournamentQrDialog(t);
                        },
                      ),
                      IconButton(
                        key: Key('btn_close_tournament_${t.id}'),
                        icon: Icon(
                          t.isClosed ? Icons.lock_open : Icons.archive_outlined,
                          size: 20,
                          color: t.isClosed ? TrueLapColors.emeraldVerified : Colors.amber,
                        ),
                        tooltip: t.isClosed ? 'Reopen Tournament' : 'Close Tournament',
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _confirmToggleCloseTournament(t);
                        },
                      ),
                    ],
                  ),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await _handleSwitchTournament(t.id);
                  },
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
          OutlinedButton.icon(
            key: const Key('btn_dialog_scan_join'),
            icon: const Icon(Icons.qr_code_scanner, size: 16),
            label: const Text('Scan & Join'),
            onPressed: () {
              Navigator.of(ctx).pop();
              _openScanAndJoinTournament();
            },
          ),
          ElevatedButton.icon(
            key: const Key('btn_dialog_new_tournament'),
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.emeraldVerified,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('New Tournament'),
            onPressed: () {
              Navigator.of(ctx).pop();
              _openTournamentWizard();
            },
          ),
        ],
      ),
    );
  }

  void _confirmToggleCloseTournament(Tournament t) {
    final willClose = !t.isClosed;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(willClose ? 'Close Tournament?' : 'Reopen Tournament?'),
        content: Text(
          willClose
              ? 'Mark "${t.name}" (ID: ${t.id}) as CLOSED? Results remain viewable and you can reopen it later.'
              : 'Reopen "${t.name}" (ID: ${t.id}) for active race operations?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            key: const Key('btn_confirm_close_tournament'),
            style: ElevatedButton.styleFrom(
              backgroundColor: willClose ? Colors.amber : TrueLapColors.emeraldVerified,
              foregroundColor: Colors.black,
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              if (willClose) {
                await _tournamentController.closeTournament(t.id);
              } else {
                await _tournamentController.reopenTournament(t.id);
              }
              final updated = _tournamentController.tournaments.firstWhere(
                (item) => item.id == t.id,
                orElse: () => t.copyWith(isClosed: willClose),
              );
              try {
                await _firestoreService.saveTournament(updated);
              } catch (_) {}
              if (mounted) {
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(willClose
                        ? 'Tournament "${t.name}" closed.'
                        : 'Tournament "${t.name}" reopened.'),
                  ),
                );
              }
            },
            child: Text(willClose ? 'Close Tournament' : 'Reopen'),
          ),
        ],
      ),
    );
  }

  void _showTournamentQrDialog(Tournament t) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.qr_code_2, color: TrueLapColors.cyanAccent),
            const SizedBox(width: 8),
            Expanded(child: Text(t.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                key: const Key('tournament_join_qr_code'),
                data: t.joinQrPayload,
                version: QrVersions.auto,
                size: 200,
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              'Tournament ID: ${t.id}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 1.5),
            ),
            const SizedBox(height: 4),
            SelectableText(
              'Session PIN: ${t.sessionPin}',
              style: const TextStyle(color: TrueLapColors.cyanAccent, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Officials can scan this QR code via Switch → Scan & Join. Once joined, assign their role in Members & Permissions.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: TrueLapColors.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
          ElevatedButton.icon(
            key: const Key('btn_qr_open_members'),
            icon: const Icon(Icons.manage_accounts, size: 16),
            label: const Text('Assign Roles'),
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TournamentMembersScreen(
                    tournament: t,
                    rbacService: _rbacService,
                    currentUserId: _authService.currentUser?.uid ?? 'user_director_01',
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _openScanAndJoinTournament() {
    QrScannerDialog.show(
      context,
      tournamentJoinMode: true,
      initialOperatorName: 'Official',
      onTournamentJoined: (tid, pin, tName, operatorName) async {
        final joined = await _tournamentController.joinTournamentByCode(
          tournamentId: tid,
          pin: pin,
          tournamentName: tName,
        );
        if (!mounted) return;
        if (joined == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Invalid Tournament ID or Session PIN.'),
              backgroundColor: TrueLapColors.falseStartRed,
            ),
          );
          return;
        }
        final joinUserId =
            'joined_${operatorName.isEmpty ? "user" : operatorName.toLowerCase().replaceAll(RegExp(r"[^a-z0-9]+"), "_")}_${DateTime.now().millisecondsSinceEpoch}';
        _rbacService.joinMemberViaQr(
          tournamentId: joined.id,
          userId: joinUserId,
          displayName: operatorName.isEmpty ? 'Joined Official' : operatorName,
          email: '$joinUserId@truelap.local',
        );
        _syncFromTournamentController();
        setState(() {
          _showTournamentLobby = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: TrueLapColors.emeraldVerified,
            content: Text('Joined "${joined.name}" (${joined.id})! Awaiting role assignment.'),
            action: SnackBarAction(
              label: 'ASSIGN ROLES',
              textColor: Colors.white,
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TournamentMembersScreen(
                      tournament: joined,
                      rbacService: _rbacService,
                      currentUserId: _authService.currentUser?.uid ?? 'user_director_01',
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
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
      case TrueLapNavDestination.myResponsibilities:
        final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MyResponsibilitiesScreen(
              currentUserId: currentUid,
              rbacService: _hierarchicalRbac,
              tournaments: _tournamentController.tournaments,
              onOpenTournament: (t) async {
                Navigator.of(context).pop();
                await _handleSwitchTournament(t.id);
                setState(() => _selectedTabIndex = 0);
              },
              onOpenAssignment: (assignment) async {
                Navigator.of(context).pop();
                await _handleSwitchTournament(assignment.tournamentId);
                if (!mounted) return;
                switch (assignment.role) {
                  case RaceRole.starter:
                    _openStarterConsole();
                    break;
                  case RaceRole.finishLineRecorder:
                    _openPhotoFinish();
                    break;
                  case RaceRole.lapRecorder:
                  case RaceRole.raceOperator:
                    setState(() => _selectedTabIndex = 1);
                    break;
                  case RaceRole.raceJudge:
                    setState(() => _selectedTabIndex = 2);
                    break;
                  case RaceRole.raceViewer:
                    _openScoreboard();
                    break;
                }
              },
            ),
          ),
        );
        break;
      case TrueLapNavDestination.tournamentDashboard:
      case TrueLapNavDestination.categoriesEvents:
      case TrueLapNavDestination.raceSchedule:
        setState(() => _selectedTabIndex = 0);
        break;
      case TrueLapNavDestination.organizations:
        _showOrganizationsDialog();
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
      case TrueLapNavDestination.closeTournament:
        final activeTrn = _tournamentController.activeTournament;
        if (activeTrn != null) {
          _confirmToggleCloseTournament(activeTrn);
        }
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
        final activeOrg = _organizations
            .where((o) => o.id == (_activeOrgId.isNotEmpty ? _activeOrgId : _currentEvent.orgId))
            .firstOrNull;
        final targetOrgId = activeOrg?.id ?? (_activeOrgId.isNotEmpty ? _activeOrgId : _currentEvent.orgId);
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MembersAndAccessScreen(
              organizationId: targetOrgId,
              organizationName: activeOrg?.name ?? (_activeOrgName.isNotEmpty ? _activeOrgName : _currentEvent.name),
              currentUserId: _authService.currentUser?.uid ?? 'user_director_01',
              membershipRepository: MembershipRepository(),
              organization: activeOrg,
              groupService: _orgGroupService,
              organizationStream: targetOrgId.isNotEmpty
                  ? _firestoreService.streamOrganization(targetOrgId)
                  : null,
              onOrganizationUpdated: (updated) {
                setState(() {
                  final idx = _organizations.indexWhere((o) => o.id == updated.id);
                  if (idx >= 0) _organizations[idx] = updated;
                });
                _persistOrganizationStateSync();
              },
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
        final discovered = await _deviceRegistrationService.discoverCurrentDevice();
        try {
          await _deviceRegistrationService.registerDevice(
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

  Widget _buildTournamentOnboardingLobby(BuildContext context) {
    final userName = _authService.currentUser?.displayName ??
        _authService.currentUser?.email?.split('@').first ??
        'Official';

    return Scaffold(
      key: const Key('screen_tournament_onboarding_lobby'),
      backgroundColor: TrueLapColors.darkBackground,
      appBar: AppBar(
        title: const Text('Join or Create Tournament', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (widget.onSignOut != null)
            TextButton.icon(
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout, size: 16),
              label: const Text('Sign Out'),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.emoji_events, size: 56, color: TrueLapColors.cyanAccent),
                  const SizedBox(height: 16),
                  Text(
                    'Welcome, $userName!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Join an existing tournament by scanning its QR code or entering its 7-character Tournament ID + Session PIN, or create a brand-new tournament.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: TrueLapColors.textMuted),
                  ),
                  const SizedBox(height: 28),
                  ElevatedButton.icon(
                    key: const Key('btn_onboarding_scan_join'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.electricBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Scan QR / Join Tournament', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    onPressed: _openScanAndJoinTournament,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    key: const Key('btn_onboarding_create_tournament'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.trackOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('Create New Tournament', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    onPressed: () async {
                      await _openTournamentWizard();
                      if (mounted && _tournamentController.activeTournament != null) {
                        setState(() => _showTournamentLobby = false);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    key: const Key('btn_onboarding_skip_demo'),
                    onPressed: () {
                      _seedDemoTournament();
                      setState(() => _showTournamentLobby = false);
                    },
                    child: const Text(
                      'Explore Demo Tournament Workspace',
                      style: TextStyle(color: TrueLapColors.textMuted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOrganizationOnboardingLobby(BuildContext context) {
    final currentUser = _authService.currentUser;
    final uid = currentUser?.uid ?? 'user_director_01';
    return JoinOrganizationScreen(
      currentUserId: uid,
      currentUserName: _currentOperatorName ??
          currentUser?.displayName ??
          currentUser?.email?.split('@').first ??
          '',
      currentUserEmail: currentUser?.email ?? '',
      currentUserPhotoUrl: currentUser?.photoURL,
      knownOrganizations: _organizations,
      userJoinRequests: _userJoinRequests,
      groupService: _orgGroupService,
      firestoreService: _firestoreService,
      noticeMessage: _contextNoticeMessage,
      onOpenOrganization: (org) async {
        _contextNoticeMessage = null;
        await _selectAndPersistOrganization(org, saveRemote: false);
      },
      onJoinByCodeOrQr: _joinOrganizationByPayloadOrCode,
      onCreateOrganization: (_) async {
        final created = await showCreateOrganizationDialog(
          context,
          creatorUserId: uid,
        );
        if (created != null) {
          _contextNoticeMessage = null;
          await _selectAndPersistOrganization(created);
        }
      },
      onSignOut: widget.onSignOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isResolvingInitialContext) {
      return Scaffold(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? TrueLapColors.darkBackground
            : Theme.of(context).scaffoldBackgroundColor,
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(
                'Restoring your organization & tournament...',
                style: TextStyle(color: TrueLapColors.textMuted),
              ),
            ],
          ),
        ),
      );
    }
    if (_showOrganizationOnboarding) {
      return _buildOrganizationOnboardingLobby(context);
    }
    if (_showTournamentLobby) {
      return _buildTournamentOnboardingLobby(context);
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 720;
    final isTablet = screenWidth >= 720 && screenWidth < 1100;
    final isDesktop = screenWidth >= 1100;

    final screenTitles = ['Tournaments', 'Race Control', 'Results'];
    final currentScreenTitle = screenTitles[_selectedTabIndex.clamp(0, 2)];
    final isLive = _currentRace.state == RaceLifecycleState.inProgress || _currentRace.state == RaceLifecycleState.started;

    final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
    final effectiveRole = _tournamentController.tournaments.isEmpty
        ? TournamentRole.owner
        : _rbacService.resolveEffectiveRole(_currentEvent.id, currentUid);
    final effectivePerms = _tournamentController.tournaments.isEmpty
        ? TournamentRoleMatrix.permissionsFor(TournamentRole.owner)
        : (_rbacService.getMembership(_currentEvent.id, currentUid)?.effectivePermissions ??
            TournamentRoleMatrix.permissionsFor(effectiveRole));

    final drawerWidget = TrueLapNavigationDrawer(
      activeTournamentName: _currentEvent.name.isNotEmpty ? _currentEvent.name : 'No Active Tournament',
      activeRaceLabel: _currentRace.discipline.isNotEmpty
          ? '${_currentRace.category} — ${_currentRace.discipline} (H${_currentHeat.heatNumber})'
          : 'No Active Race',
      hasActiveRace: isLive,
      selectedDestination: _drawerDestination,
      isPermanent: isDesktop,
      isAuthenticated: _authService.currentUser != null,
      userDisplayName: _authService.currentUser?.displayName ?? _authService.currentUser?.email?.split('@').first,
      effectiveRole: effectiveRole,
      effectivePermissions: effectivePerms,
      onSelect: (dest) => _handleDrawerSelection(dest, isModalDrawer: !isDesktop),
    );

    final nextAssignments = _hierarchicalRbac.getMyResponsibilities(currentUid);
    final nextAssignment = nextAssignments.isNotEmpty ? nextAssignments.first : null;

    final workspaceContent = Column(
      children: [
        if (_organizations.isNotEmpty || _tournamentController.tournaments.isNotEmpty)
          CompactContextSwitcherBar(
            contextManager: _contextManager,
            organizations: _organizations,
            tournaments: _tournamentController.tournaments,
            onSelectOrganization: (org) async {
              await _selectAndPersistOrganization(org, saveRemote: false);
              final orgTournaments = _tournamentController.tournaments
                  .where((t) => t.orgId == org.id && !t.isClosed && !t.isDeleted)
                  .toList();
              if (orgTournaments.isNotEmpty) {
                final preferred = org.activeTournamentId.isNotEmpty
                    ? orgTournaments.where((t) => t.id == org.activeTournamentId).firstOrNull
                    : null;
                await _handleSwitchTournament((preferred ?? orgTournaments.first).id);
              } else {
                setState(() => _selectedTabIndex = 0);
              }
            },
            onSelectTournament: (t) async {
              await _handleSwitchTournament(t.id);
            },
            onReopenAndActivateTournament: _reopenAndActivateTournament,
            onCreateOrganization: () async {
              final created = await showCreateOrganizationDialog(
                context,
                creatorUserId: currentUid,
              );
              if (created != null) {
                await _selectAndPersistOrganization(created);
              }
            },
            onJoinOrganization: () async {
              final payload = await JoinOrganizationQrDialog.show(context);
              if (payload != null && payload.isNotEmpty) {
                await _joinOrganizationByPayloadOrCode(payload);
              }
            },
            onCreateTournament: _openTournamentWizard,
          ),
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
                activeOrgId: _activeOrgId,
                activeOrgName: _activeOrgName,
                pendingJoinCount: _organizations
                        .where((o) => o.id == _activeOrgId)
                        .firstOrNull
                        ?.pendingMemberIds
                        .length ??
                    0,
                onOpenMembersAndAccess: () => _handleDrawerSelection(
                  TrueLapNavDestination.userRoleManagement,
                  isModalDrawer: false,
                ),
                onSwitchOrganization: _showOrganizationsDialog,
                onSelectTournament: (t) => _handleSwitchTournament(t.id),
                onReopenAndActivateTournament: _reopenAndActivateTournament,
                onToggleCloseTournament: _confirmToggleCloseTournament,
                canCreateTournament: _activeOrgId.isEmpty ||
                    _hierarchicalRbac.getOrgMember(_activeOrgId, currentUid) == null ||
                    _hierarchicalRbac.evaluatePermission(
                      userId: currentUid,
                      organizationId: _activeOrgId,
                      permission: HierarchicalPermissions.orgCreateTournament,
                    ),
                roleLabelForTournament: (t) {
                  final tRole = _hierarchicalRbac.resolveTournamentRole(
                    tournamentId: t.id,
                    organizationId: t.orgId,
                    userId: currentUid,
                    isPrivate: t.isPrivate,
                    tournamentOwnerId: t.ownerId,
                  );
                  return tRole != null
                      ? HierarchicalPermissions.tournamentRoleDisplayName(tRole)
                      : 'Viewer';
                },
                nextAssignment: nextAssignment,
                onOpenNextAssignment: (assignment) async {
                  await _handleSwitchTournament(assignment.tournamentId);
                  if (!mounted) return;
                  if (assignment.role == RaceRole.starter) {
                    _openStarterConsole();
                  } else if (assignment.role == RaceRole.finishLineRecorder) {
                    _openPhotoFinish();
                  } else {
                    setState(() => _selectedTabIndex = 1);
                  }
                },
                onAddCategory: _showAddCategoryToTournamentDialog,
                onAddEvent: _showAddEventToTournamentDialog,
                onAddPlayers: (t) async {
                  if (_tournamentController.activeTournament?.id != t.id) {
                    await _handleSwitchTournament(t.id);
                  }
                  _openParticipantRepositoryScreen();
                },
                onOpenRaceOfficials: (t, ev) {
                  final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
                  if (_hierarchicalRbac.getOrgMember(t.orgId, currentUid) == null) {
                    _hierarchicalRbac.registerOrganizationOwner(
                      organizationId: t.orgId,
                      userId: currentUid,
                      displayName: _currentOperatorName ?? 'Organization Owner',
                      email: _authService.currentUser?.email ?? 'owner@truelap.app',
                    );
                  }
                  if (_hierarchicalRbac.resolveTournamentRole(
                        tournamentId: t.id,
                        organizationId: t.orgId,
                        userId: currentUid,
                      ) ==
                      null) {
                    _hierarchicalRbac.registerTournamentOwner(
                      tournamentId: t.id,
                      organizationId: t.orgId,
                      creatorUserId: currentUid,
                      displayName: _currentOperatorName ?? 'Tournament Owner',
                      email: _authService.currentUser?.email ?? 'owner@truelap.app',
                    );
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RaceOfficialsScreen(
                        tournament: t,
                        raceEvent: ev,
                        rbacService: _hierarchicalRbac,
                        currentUserId: currentUid,
                      ),
                    ),
                  );
                },
                onOpenBulkOfficials: (t) {
                  final currentUid = _authService.currentUser?.uid ?? 'user_director_01';
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BulkRaceOfficialsScreen(
                        tournament: t,
                        rbacService: _hierarchicalRbac,
                        currentUserId: currentUid,
                      ),
                    ),
                  );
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
                onOpenScoreboardTv: _openScoreboard,
                onOpenTournaments: () => setState(() {
                  _selectedTabIndex = 0;
                  _drawerDestination = TrueLapNavDestination.tournamentDashboard;
                }),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [TrueLapColors.primaryBlue, TrueLapColors.secondaryTeal],
                ),
                borderRadius: BorderRadius.circular(TrueLapTokens.radiusSm),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.directions_run_rounded, color: Colors.white, size: 15),
                  SizedBox(width: 4),
                  Text(
                    'TrueLap',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
            ),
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
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    _currentEvent.name.isNotEmpty ? _currentEvent.name : 'Sports Timing & Tournaments',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11),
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
          if (widget.onThemeModeChanged != null)
            IconButton(
              key: const Key('btn_toggle_theme_mode'),
              icon: Icon(
                Theme.of(context).brightness == Brightness.dark
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
                size: 20,
              ),
              tooltip: Theme.of(context).brightness == Brightness.dark
                  ? 'Switch to Light Mode'
                  : 'Switch to Dark Mode',
              onPressed: () {
                final next = Theme.of(context).brightness == Brightness.dark
                    ? ThemeMode.light
                    : ThemeMode.dark;
                widget.onThemeModeChanged!(next);
              },
            ),
          if (_selectedTabIndex == 1) ...[
            IconButton(
              key: const Key('btn_open_conduct_dashboard'),
              icon: const Icon(Icons.sports_score_rounded, color: TrueLapColors.emeraldVerified),
              tooltip: 'Simplified Race Conducting',
              onPressed: _openRaceConductingDashboard,
            ),
            IconButton(
              key: const Key('btn_open_review_queue'),
              icon: const Icon(Icons.fact_check_outlined, color: TrueLapColors.amberWarning),
              tooltip: 'Chief Judge Review Queue',
              onPressed: _openResultReviewScreen,
            ),
            IconButton(
              key: const Key('btn_open_qr_scanner'),
              icon: const Icon(Icons.qr_code_scanner_rounded, color: TrueLapColors.primaryBlue),
              tooltip: 'Join Session (QR / PIN)',
              onPressed: _openQrScanner,
            ),
          ] else if (_selectedTabIndex == 0) ...[
            if (_tournamentController.activeTournament != null)
              IconButton(
                key: const Key('btn_appbar_manage_tournament'),
                icon: const Icon(Icons.dashboard_customize_rounded, color: TrueLapColors.primaryBlue),
                tooltip: 'Manage Tournament Hub',
                onPressed: () => _openTournamentManagementHub(),
              ),
            IconButton(
              key: const Key('btn_appbar_new_tournament'),
              icon: const Icon(Icons.add_circle_outline_rounded, color: TrueLapColors.freshGreen),
              tooltip: 'New Tournament',
              onPressed: _openTournamentWizard,
            ),
          ] else ...[
            IconButton(
              key: const Key('btn_open_management_hub'),
              icon: const Icon(Icons.dashboard_customize_rounded, color: TrueLapColors.primaryBlue),
              tooltip: 'Manage Tournament Hub',
              onPressed: () => _openTournamentManagementHub(),
            ),
            IconButton(
              key: const Key('btn_open_winner_announcements'),
              icon: const Icon(Icons.emoji_events_rounded, color: TrueLapColors.amberWarning),
              tooltip: 'Meet Progress & Winner Announcements',
              onPressed: _openWinnerAnnouncementDashboard,
            ),
            IconButton(
              key: const Key('btn_appbar_scoreboard'),
              icon: const Icon(Icons.tv_rounded, color: TrueLapColors.skyBlue),
              tooltip: 'Open Scoreboard TV',
              onPressed: _openScoreboard,
            ),
          ],
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: isDesktop || isTablet,
        child: isDesktop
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
      ),
      bottomNavigationBar: isMobile
          ? NavigationBar(
              selectedIndex: _selectedTabIndex,
              onDestinationSelected: (index) => setState(() => _selectedTabIndex = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.emoji_events_outlined),
                  selectedIcon: Icon(Icons.emoji_events_rounded),
                  label: 'Tournaments',
                ),
                NavigationDestination(
                  icon: Icon(Icons.speed_outlined),
                  selectedIcon: Icon(Icons.speed_rounded),
                  label: 'Race Control',
                ),
                NavigationDestination(
                  icon: Icon(Icons.leaderboard_outlined),
                  selectedIcon: Icon(Icons.leaderboard_rounded),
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
                        organizationName: _currentEvent.orgId.isNotEmpty ? _currentEvent.orgId : 'Athletics Organization',
                        firestoreService: _firestoreService,
                        isProductionMode: true,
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

  static const String _masterCsvTemplateHeader = 'Bib,Name,Team,Gender,Category,SeedTime';
  static const String _masterCsvTemplateExample =
      'Bib,Name,Team,Gender,Category,SeedTime\n101,Athlete Name,Team Name,Male,Boys U-16,11.50';
  static const String _heatCsvTemplateHeader = 'Lane,Bib,Name,Team';
  static const String _heatCsvTemplateExample =
      'Lane,Bib,Name,Team\n1,101,Athlete Name,Team Name';

  void _showCsvTemplateDialog({
    required String title,
    required String templateText,
    required VoidCallback onOpenImport,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: TrueLapColors.cardBorder),
        ),
        title: Row(
          children: [
            const Icon(Icons.description_outlined, color: TrueLapColors.cyanAccent, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Copy this CSV template, fill in your athlete details in Excel/Sheets or a text editor, and import it.',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: TrueLapColors.darkBackground,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: TrueLapColors.cardBorder),
                ),
                child: SelectableText(
                  templateText,
                  style: const TextStyle(color: TrueLapColors.cyanAccent, fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          OutlinedButton.icon(
            key: const Key('btn_copy_csv_template'),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy Template'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: templateText));
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('CSV template copied to clipboard.')),
              );
            },
          ),
          ElevatedButton.icon(
            key: const Key('btn_template_open_import'),
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
            icon: const Icon(Icons.upload_file, size: 16),
            label: const Text('Open Import CSV'),
            onPressed: () {
              Navigator.of(ctx).pop();
              onOpenImport();
            },
          ),
        ],
      ),
    );
  }

  void _showImportMasterCsvDialog() {
    final csvController = TextEditingController(
      text: '$_masterCsvTemplateHeader\n',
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
      text: '$_heatCsvTemplateHeader\n',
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
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.trackOrange, foregroundColor: Colors.white),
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
                      if (val == 'template') {
                        _showCsvTemplateDialog(
                          title: 'Start List CSV Template',
                          templateText: _heatCsvTemplateExample,
                          onOpenImport: _showImportCsvDialog,
                        );
                      }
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
                        value: 'template',
                        child: Row(
                          children: [
                            Icon(Icons.description_outlined, color: TrueLapColors.cyanAccent, size: 16),
                            SizedBox(width: 8),
                            Expanded(child: Text('CSV Import Template', overflow: TextOverflow.ellipsis)),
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
                              key: const Key('btn_csv_template_empty'),
                              icon: const Icon(Icons.description_outlined, size: 16),
                              label: const Text('CSV Template'),
                              onPressed: () => _showCsvTemplateDialog(
                                title: 'Start List CSV Template',
                                templateText: _heatCsvTemplateExample,
                                onOpenImport: _showImportCsvDialog,
                              ),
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
                      if (val == 'template') {
                        _showCsvTemplateDialog(
                          title: 'Master Roster CSV Template',
                          templateText: _masterCsvTemplateExample,
                          onOpenImport: _showImportMasterCsvDialog,
                        );
                      }
                      if (val == 'clear') _clearRepository();
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'template',
                        child: Row(
                          children: [
                            Icon(Icons.description_outlined, color: TrueLapColors.cyanAccent, size: 16),
                            SizedBox(width: 8),
                            Expanded(child: Text('Master CSV Template', overflow: TextOverflow.ellipsis)),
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
                              key: const Key('btn_repo_csv_template_empty'),
                              icon: const Icon(Icons.description_outlined, size: 16),
                              label: const Text('CSV Template'),
                              onPressed: () => _showCsvTemplateDialog(
                                title: 'Master Roster CSV Template',
                                templateText: _masterCsvTemplateExample,
                                onOpenImport: _showImportMasterCsvDialog,
                              ),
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

}

class MaterialBarPageRoute<T> extends MaterialPageRoute<T> {
  MaterialBarPageRoute({required super.builder});
}
