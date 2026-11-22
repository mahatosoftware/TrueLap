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
  final Heat? initialHeat;
  final List<RankedAthlete>? initialRankings;

  const TrueLapApp({
    super.key,
    this.authService,
    this.initialUserAuthenticated = false,
    this.initialEvent,
    this.initialRace,
    this.initialHeat,
    this.initialRankings,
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
        initialHeat: initialHeat,
        initialRankings: initialRankings,
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  final FirebaseAuthService? authService;
  final bool initialUserAuthenticated;
  final Event? initialEvent;
  final Race? initialRace;
  final Heat? initialHeat;
  final List<RankedAthlete>? initialRankings;

  const AuthGate({
    super.key,
    this.authService,
    this.initialUserAuthenticated = false,
    this.initialEvent,
    this.initialRace,
    this.initialHeat,
    this.initialRankings,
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
      initialHeat: widget.initialHeat,
      initialRankings: widget.initialRankings,
    );
  }
}

class TrueLapHomeScreen extends StatefulWidget {
  final FirebaseAuthService? authService;
  final VoidCallback? onSignOut;
  final Event? initialEvent;
  final Race? initialRace;
  final Heat? initialHeat;
  final List<RankedAthlete>? initialRankings;

  const TrueLapHomeScreen({
    super.key,
    this.authService,
    this.onSignOut,
    this.initialEvent,
    this.initialRace,
    this.initialHeat,
    this.initialRankings,
  });

  @override
  State<TrueLapHomeScreen> createState() => _TrueLapHomeScreenState();
}

class _TrueLapHomeScreenState extends State<TrueLapHomeScreen> {
  int _selectedTabIndex = 0;

  // Active Competition Fixture Data
  late Event _currentEvent;
  late Race _currentRace;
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
      id: 'evt_state_2026',
      orgId: 'org_st_jude',
      name: 'St. Jude Annual Athletics Championship 2026',
      venue: 'Main Synthetic Track & Field',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 2)),
    );

    _currentRace = widget.initialRace ?? const Race(
      id: 'race_boys_100m_final',
      eventId: 'evt_state_2026',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m Final',
      distanceMeters: 100,
      state: RaceLifecycleState.ready,
    );

    _currentHeat = widget.initialHeat ?? const Heat(
      id: 'heat_100m_01',
      raceId: 'race_boys_100m_final',
      heatNumber: 1,
      lanes: [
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

    _currentRankings = widget.initialRankings ?? [
      const RankedAthlete(rank: 1, laneNumber: 3, bibNumber: '101', participantName: 'Aryan Sharma', teamName: 'Green House', elapsedMillis: 11416, formattedTime: '11.416', points: 10),
      const RankedAthlete(rank: 2, laneNumber: 4, bibNumber: '102', participantName: 'Dev Patel', teamName: 'Blue House', elapsedMillis: 11425, formattedTime: '11.425', points: 7),
      const RankedAthlete(rank: 3, laneNumber: 2, bibNumber: '103', participantName: 'Rohan Gupta', teamName: 'Red House', elapsedMillis: 11433, formattedTime: '11.433', points: 5),
      const RankedAthlete(rank: 4, laneNumber: 5, bibNumber: '104', participantName: 'Aditya Verma', teamName: 'Yellow House', elapsedMillis: 11620, formattedTime: '11.620', points: 3),
      const RankedAthlete(rank: 5, laneNumber: 6, bibNumber: '105', participantName: 'Kabir Khan', teamName: 'Green House', elapsedMillis: 11840, formattedTime: '11.840', points: 1),
    ];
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
              }
              _currentRace = _currentRace.copyWith(state: RaceLifecycleState.approved);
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
                _currentRankings = [];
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
                  Text(
                    '${_currentRace.category} — ${_currentRace.discipline}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _currentHeat.lanes.isEmpty
                        ? '0 Athletes Enrolled • Tap Athletes tab to add lanes or import CSV'
                        : '${_currentHeat.lanes.length} Athletes Enrolled • Lanes ${_currentHeat.lanes.map((l) => l.laneNumber).join(", ")} Assigned • ${_currentRace.state.name.toUpperCase()}',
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: const Color(0xFF0F172A),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'CHECKED-IN ATHLETES (${_currentHeat.lanes.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: TrueLapColors.textMuted, letterSpacing: 0.8),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton.icon(
                    key: const Key('btn_add_athlete'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.electricBlue,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 32),
                    ),
                    icon: const Icon(Icons.person_add, size: 14),
                    label: const Text('Add Athlete', style: TextStyle(fontSize: 11)),
                    onPressed: _showAddAthleteDialog,
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    key: const Key('btn_import_csv'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      minimumSize: const Size(0, 32),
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
                        const Text(
                          'Enroll athletes for this heat manually with "+ Add Athlete", import a CSV start list, or load a sample training heat.',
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
                      lanes: [..._currentHeat.lanes, newLane],
                    );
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
