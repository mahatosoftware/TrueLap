import 'dart:async';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/auth/auth_dialog.dart';
import 'package:truelap/features/auth/login_screen.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/devices/device_hub_screen.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/manual/operator_manual_screen.dart';
import 'package:truelap/features/photo_finish/finish_line_workspace_screen.dart';
import 'package:truelap/features/reports/certificate_generator.dart';
import 'package:truelap/features/scoreboard/scoreboard_tv_screen.dart';
import 'package:truelap/features/starter/starter_screen.dart';
import 'package:truelap/features/timing/timing_engine.dart';

class TrueLapApp extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TrueLap',
      debugShowCheckedModeBanner: false,
      theme: TrueLapTheme.darkTheme,
      home: AuthGate(
        authService: authService,
        initialUserAuthenticated: initialUserAuthenticated,
        initialEvent: initialEvent,
        initialRace: initialRace,
        initialRaces: initialRaces,
        initialHeat: initialHeat,
        initialRankings: initialRankings,
        initialParticipants: initialParticipants,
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
  });

  @override
  State<TrueLapHomeScreen> createState() => _TrueLapHomeScreenState();
}

class _TrueLapHomeScreenState extends State<TrueLapHomeScreen> {
  int _selectedTabIndex = 0;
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
  bool _autoAdjudicateOnOpen = true;

  @override
  void initState() {
    super.initState();

    _authService = widget.authService ?? FirebaseAuthService();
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
    );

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
          onStartTriggered: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Start Gun Triggered! T0 Locked across all devices.')),
            );
          },
          onFalseStartAborted: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('False Start Recall Dispatched! Siren Sounded.')),
            );
          },
        ),
      ),
    );
  }

  void _openDeviceHub() {
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => DeviceHubScreen(
          sessionPin: '482910',
          onProceedToStarter: () {
            Navigator.of(context).pop();
            _openStarterConsole();
          },
        ),
      ),
    );
  }

  void _openPhotoFinish() {
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => FinishLineWorkspaceScreen(
          event: _currentEvent,
          race: _currentRace,
          heat: _currentHeat,
          cameraSyncEngine: _cameraSyncEngine,
          autoAdjudicateOnOpen: _autoAdjudicateOnOpen,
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

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Official Adjudication Sealed! Hash: ${evidence.evidencePackageHash.substring(0, 16)}... Standings updated!'),
                backgroundColor: TrueLapColors.emeraldVerified,
              ),
            );
          },
        ),
      ),
    );
  }

  void _openScoreboard() {
    Navigator.of(context).push(
      MaterialBarPageRoute(
        builder: (_) => ScoreboardTvScreen(
          event: _currentEvent,
          race: _currentRace,
          heat: _currentHeat,
          rankings: _currentRankings,
          isOfficial: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isCompact = screenWidth < 600;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: isCompact ? 0 : NavigationToolbar.kMiddleSpacing,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset(
            'assets/icons/launcher_icon.png',
            fit: BoxFit.contain,
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('TrueLap', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, letterSpacing: 0.5)),
                  SizedBox(width: 6),
                  Text('PRO', style: TextStyle(color: TrueLapColors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 10)),
                ],
              ),
            ),
            Text(
              _currentEvent.name,
              style: const TextStyle(fontSize: 11, color: TrueLapColors.textMuted),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('btn_open_manual'),
            icon: const Icon(Icons.menu_book, color: TrueLapColors.cyanAccent, size: 20),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            tooltip: 'Operator Manual & Rules',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const OperatorManualScreen()),
              );
            },
          ),
          Tooltip(
            message: 'Clock Sync: ±0.8ms (PTP Lock)',
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
              padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 10, vertical: 4),
              decoration: BoxDecoration(
                color: TrueLapColors.emeraldVerified.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: TrueLapColors.emeraldVerified, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.bolt, color: TrueLapColors.emeraldVerified, size: 14),
                  if (!isCompact) ...[
                    const SizedBox(width: 4),
                    const Text('Sync: ±0.8ms', style: TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 11)),
                  ],
                ],
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => AuthDialog.show(context, authService: _authService),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
              padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 10, vertical: 4),
              decoration: BoxDecoration(
                color: _authService.currentUser != null
                    ? TrueLapColors.electricBlue.withOpacity(0.2)
                    : TrueLapColors.darkCard,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _authService.currentUser != null
                      ? TrueLapColors.electricBlue
                      : TrueLapColors.cardBorder,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _authService.currentUser != null ? Icons.verified : Icons.cloud_outlined,
                    color: _authService.currentUser != null
                        ? TrueLapColors.cyanAccent
                        : TrueLapColors.textMuted,
                    size: 14,
                  ),
                  if (!isCompact) ...[
                    const SizedBox(width: 6),
                    Text(
                      _authService.currentUser?.displayName ??
                          _authService.currentUser?.email?.split('@').first ??
                          'Sign In',
                      style: TextStyle(
                        color: _authService.currentUser != null ? Colors.white : TrueLapColors.textMuted,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          IconButton(
            key: const Key('btn_logout'),
            icon: const Icon(Icons.logout, color: TrueLapColors.falseStartRed, size: 20),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            tooltip: 'Sign Out',
            onPressed: () => _confirmSignOut(context),
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedTabIndex,
        children: [
          _buildDashboardTab(),
          _buildRaceOperationsTab(),
          _buildAthletesTab(),
          _buildChampionshipTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: (index) => setState(() => _selectedTabIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard, color: TrueLapColors.electricBlue),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.sports_outlined),
            selectedIcon: Icon(Icons.sports, color: TrueLapColors.electricBlue),
            label: 'Race Ops',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_alt_outlined),
            selectedIcon: Icon(Icons.people_alt, color: TrueLapColors.electricBlue),
            label: 'Athletes',
          ),
          NavigationDestination(
            icon: Icon(Icons.emoji_events_outlined),
            selectedIcon: Icon(Icons.emoji_events, color: TrueLapColors.electricBlue),
            label: 'Championship',
          ),
        ],
      ),
    );
  }

  void _showEditCompetitionDialog() {
    final eventNameController = TextEditingController(text: _currentEvent.name);
    final venueController = TextEditingController(text: _currentEvent.venue);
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
                setState(() {
                  _currentEvent = Event(
                    id: _currentEvent.id,
                    orgId: _currentEvent.orgId,
                    name: eventNameController.text.trim(),
                    venue: venueController.text.trim(),
                    startDate: _currentEvent.startDate,
                    endDate: _currentEvent.endDate,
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
                Navigator.of(ctx).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Competition and Race details updated successfully!'),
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
                subtitle: 'PIN: 482910 • 4 Devices',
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
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            color: Color(0xFF1E293B),
            border: Border(bottom: BorderSide(color: TrueLapColors.cardBorder)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '${_currentRace.category} — ${_currentRace.discipline}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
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
                        style: const TextStyle(color: TrueLapColors.cyanAccent, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(width: 4),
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
                  const SizedBox(width: 4),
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
                    icon: const Icon(Icons.more_vert, size: 18, color: Colors.white70),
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
                        const Text(
                          'No Athletes Enrolled in Current Heat',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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

    return Column(
      children: [
        // Action Bar for Repository
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: Color(0xFF1E293B),
            border: Border(bottom: BorderSide(color: TrueLapColors.cardBorder)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'EVENT REPOSITORY (${_eventParticipants.length} ATHLETES)',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: TrueLapColors.textMuted, letterSpacing: 0.8),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(width: 4),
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
                    icon: const Icon(Icons.more_vert, size: 18, color: Colors.white70),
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
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: TrueLapColors.darkSurface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Search athlete by name, bib number, or team...',
                  hintStyle: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                  prefixIcon: const Icon(Icons.search, size: 18, color: TrueLapColors.textMuted),
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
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
                        label: Text(cat, style: TextStyle(color: isSelected ? Colors.black : Colors.white, fontSize: 11)),
                        selected: isSelected,
                        selectedColor: TrueLapColors.cyanAccent,
                        backgroundColor: TrueLapColors.darkCard,
                        onSelected: (_) => setState(() => _selectedCategoryFilter = cat),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),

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
                        const Text(
                          'Event Player Repository is Empty',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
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
