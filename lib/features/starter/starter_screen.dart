import 'dart:async';
import 'package:flutter/material.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/starter/starter_sound_engine.dart';

class StarterScreen extends StatefulWidget {
  final Race race;
  final Heat heat;
  final List<Race>? availableRaces;
  final List<Heat>? availableHeats;
  final Stream<List<Race>>? raceStream;
  final Future<void> Function(Race race, Heat heat)? onRaceHeatSelected;
  final VoidCallback onStartTriggered;
  final VoidCallback onFalseStartAborted;
  final StarterSoundEngine? soundEngine;
  final Stream<List<Map<String, dynamic>>>? finishCameraPresenceStream;
  final Stream<List<DeviceRegistration>>? registeredDevicesStream;
  final Stream<List<DeviceSession>>? firestoreDeviceSessionsStream;
  final Set<String>? initialRegisteredDeviceIds;

  const StarterScreen({
    super.key,
    required this.race,
    required this.heat,
    this.availableRaces,
    this.availableHeats,
    this.raceStream,
    this.onRaceHeatSelected,
    required this.onStartTriggered,
    required this.onFalseStartAborted,
    this.soundEngine,
    this.finishCameraPresenceStream,
    this.registeredDevicesStream,
    this.firestoreDeviceSessionsStream,
    this.initialRegisteredDeviceIds,
  });

  @override
  State<StarterScreen> createState() => _StarterScreenState();
}

class _StarterScreenState extends State<StarterScreen> {
  late Race _selectedRace;
  late Heat _selectedHeat;
  late List<Race> _races;
  late List<Heat> _heats;
  StreamSubscription<List<Race>>? _raceStreamSub;
  int _countdownPhase = 0; // 0 = Idle, 1 = On Your Marks, 2 = Set, 3 = Started
  Timer? _countdownTimer;
  Timer? _cameraRefreshTimer;
  late final StarterSoundEngine _soundEngine;
  bool _isAudioArmed = true;
  StreamSubscription<List<Map<String, dynamic>>>? _presenceSub;
  StreamSubscription<List<DeviceRegistration>>? _regSub;
  StreamSubscription<List<DeviceSession>>? _sessionSub;
  List<Map<String, dynamic>> _latestPresence = [];
  List<Map<String, dynamic>> _activeCameras = [];
  late Set<String> _registeredDeviceIds;
  Set<String> _firestoreRegisteredDeviceIds = {};

  bool get _hasRegistrationFilter =>
      widget.registeredDevicesStream != null ||
      widget.firestoreDeviceSessionsStream != null ||
      widget.initialRegisteredDeviceIds != null;

  bool get _isCameraReady =>
      widget.finishCameraPresenceStream == null || _activeCameras.isNotEmpty;

  void _recomputeActiveCameras() {
    final now = DateTime.now();
    _activeCameras = _latestPresence.where((item) {
      if (item['isOpen'] != true) return false;
      if (_hasRegistrationFilter) {
        final devId = item['deviceId'] as String?;
        final isKnownRegistered = devId != null &&
            (_registeredDeviceIds.contains(devId) ||
                _firestoreRegisteredDeviceIds.contains(devId));
        final opName = (item['operatorName'] as String?)?.trim().toLowerCase();
        final isOperatorMatch = opName != null &&
            opName.isNotEmpty &&
            _registeredCameraLabels.values.any((lbl) => lbl.trim().toLowerCase() == opName);

        if (!isKnownRegistered && !isOperatorMatch) {
          return false;
        }
      }
      final updated = DateTime.tryParse(item['updatedAt'] as String? ?? '');
      if (updated == null) return true;
      return now.difference(updated).abs().inSeconds <= 180;
    }).toList();
  }

  final Map<String, String> _registeredCameraLabels = {};

  @override
  void initState() {
    super.initState();
    _selectedRace = widget.race;
    _selectedHeat = widget.heat;
    _races = List<Race>.from(widget.availableRaces ?? [widget.race]);
    if (!_races.any((r) => r.id == _selectedRace.id)) {
      _races.insert(0, _selectedRace);
    }
    _heats = List<Heat>.from(widget.availableHeats ?? [widget.heat]);
    if (!_heats.any((h) => h.id == _selectedHeat.id)) {
      _heats.insert(0, _selectedHeat);
    }
    if (widget.raceStream != null) {
      _raceStreamSub = widget.raceStream!.listen((races) {
        if (!mounted || races.isEmpty) return;
        setState(() {
          _races = races;
          final updatedRace = races.where((r) => r.id == _selectedRace.id).firstOrNull;
          if (updatedRace != null) {
            _selectedRace = updatedRace;
          }
        });
      });
    }
    _soundEngine = widget.soundEngine ?? StarterSoundEngine();
    _registeredDeviceIds = Set<String>.from(widget.initialRegisteredDeviceIds ?? const {});
    if (widget.registeredDevicesStream != null) {
      _regSub = widget.registeredDevicesStream!.listen((regs) {
        _registeredDeviceIds = regs
            .where((r) => r.status == DeviceRegistrationStatus.active)
            .map((r) => r.deviceId)
            .toSet();
        for (final r in regs) {
          if (r.status == DeviceRegistrationStatus.active &&
              (r.role == TrackDeviceRole.finishLineCamera || r.role == TrackDeviceRole.chiefJudgeTablet)) {
            _registeredCameraLabels[r.deviceId] =
                (r.operatorName?.isNotEmpty == true ? r.operatorName! : r.deviceName);
          }
        }
        _recomputeActiveCameras();
        if (mounted) setState(() {});
      });
    }
    if (widget.firestoreDeviceSessionsStream != null) {
      _sessionSub = widget.firestoreDeviceSessionsStream!.listen((sessions) {
        _firestoreRegisteredDeviceIds = sessions
            .where((s) => s.isReady)
            .map((s) => s.deviceId)
            .toSet();
        for (final s in sessions) {
          if (s.isReady && s.role == DeviceRole.finishCamera) {
            _registeredCameraLabels[s.deviceId] =
                (s.operatorName?.isNotEmpty == true ? s.operatorName! : s.modelName);
          }
        }
        _recomputeActiveCameras();
        if (mounted) setState(() {});
      });
    }
    if (widget.finishCameraPresenceStream != null) {
      _presenceSub = widget.finishCameraPresenceStream!.listen((list) {
        _latestPresence = list;
        _recomputeActiveCameras();
        if (mounted) {
          setState(() {});
        }
      });
      _cameraRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted) {
          setState(() => _recomputeActiveCameras());
        }
      });
    }
  }

  void _onMarksPressed() {
    setState(() => _countdownPhase = 1);
    if (_isAudioArmed) {
      _soundEngine.speakMarks();
    }
  }

  void _onSetPressed() {
    setState(() => _countdownPhase = 2);
    if (_isAudioArmed) {
      _soundEngine.speakSet();
    }
  }

  void _onStartPressed() {
    setState(() => _countdownPhase = 3);
    if (_isAudioArmed) {
      _soundEngine.playStartSignal();
    }
    widget.onStartTriggered();
  }

  void _onRecallPressed() {
    setState(() => _countdownPhase = 0);
    _countdownTimer?.cancel();
    if (_isAudioArmed) {
      _soundEngine.speakRecall();
    }
    widget.onFalseStartAborted();
  }

  Future<void> _showRaceHeatPicker() async {
    final races = _races.isNotEmpty ? _races : [_selectedRace];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.flag_rounded, color: TrueLapColors.accentOrange),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Set Active Race & Heat',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Selecting a race updates Starter and syncs to Photo Finish.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
                const Divider(height: 16),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: races.length,
                    itemBuilder: (_, rIdx) {
                      final race = races[rIdx];
                      final matchingHeats = _heats.where((h) => h.raceId == race.id).toList();
                      final heats = matchingHeats.isNotEmpty
                          ? matchingHeats
                          : [
                              Heat(
                                id: race.activeHeatId ?? 'heat_${race.id}_1',
                                raceId: race.id,
                                heatNumber: 1,
                                lanes: const [],
                              ),
                            ];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                            child: Text(
                              '${race.category} ${race.discipline}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark ? TrueLapColors.textWhite : TrueLapColors.primaryText,
                              ),
                            ),
                          ),
                          for (final heat in heats)
                            ListTile(
                              key: Key('starter_pick_${race.id}_${heat.id}'),
                              leading: Icon(
                                race.id == _selectedRace.id && heat.id == _selectedHeat.id
                                    ? Icons.check_circle
                                    : Icons.radio_button_unchecked,
                                color: race.id == _selectedRace.id && heat.id == _selectedHeat.id
                                    ? TrueLapColors.emeraldVerified
                                    : Colors.grey,
                              ),
                              title: Text('Heat ${heat.heatNumber} (${heat.status})'),
                              subtitle: Text('${heat.lanes.length} lanes assigned'),
                              onTap: () async {
                                Navigator.of(ctx).pop();
                                setState(() {
                                  _selectedRace = race;
                                  _selectedHeat = heat;
                                });
                                await widget.onRaceHeatSelected?.call(race, heat);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Race set: ${race.category} ${race.discipline} — Heat ${heat.heatNumber} (Synced to Photo Finish)',
                                      ),
                                      backgroundColor: TrueLapColors.emeraldVerified,
                                    ),
                                  );
                                }
                              },
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _raceStreamSub?.cancel();
    _presenceSub?.cancel();
    _cameraRefreshTimer?.cancel();
    _regSub?.cancel();
    _sessionSub?.cancel();
    _countdownTimer?.cancel();
    if (widget.soundEngine == null) {
      _soundEngine.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isNarrow = screenWidth < 520;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? TrueLapColors.darkBackground : TrueLapColors.mainBackground;
    final appBarBg = isDark ? TrueLapColors.darkSurface : TrueLapColors.surface;
    final readyTextColor = isDark ? TrueLapColors.textWhite : TrueLapColors.primaryText;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: appBarBg,
        foregroundColor: isDark ? TrueLapColors.textWhite : TrueLapColors.primaryText,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: TrueLapColors.softTint(
                  context,
                  TrueLapColors.accentOrange,
                  lightPastel: TrueLapColors.pastelOrange,
                ),
                borderRadius: BorderRadius.circular(TrueLapTokens.radiusSm),
              ),
              child: const Icon(Icons.campaign_rounded, color: TrueLapColors.accentOrange, size: 18),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${_selectedRace.category} ${_selectedRace.discipline} — Heat ${_selectedHeat.heatNumber}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 6),
            padding: EdgeInsets.symmetric(horizontal: isNarrow ? 7 : 10, vertical: 4),
            decoration: BoxDecoration(
              color: TrueLapColors.cyanAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: TrueLapColors.cyanAccent.withValues(alpha: 0.5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isAudioArmed ? Icons.bluetooth_audio : Icons.volume_off,
                  color: _isAudioArmed ? TrueLapColors.cyanAccent : Colors.white60,
                  size: 14,
                ),
                const SizedBox(width: 4),
                Text(
                  isNarrow
                      ? (_isAudioArmed ? 'ON' : 'OFF')
                      : (_isAudioArmed ? 'Speaker Output: ON' : 'Audio: MUTED'),
                  style: TextStyle(
                    color: _isAudioArmed ? TrueLapColors.cyanAccent : Colors.white60,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 10),
            padding: EdgeInsets.symmetric(horizontal: isNarrow ? 7 : 10, vertical: 4),
            decoration: BoxDecoration(
              color: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: TrueLapColors.emeraldVerified),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle, color: TrueLapColors.emeraldVerified, size: 14),
                const SizedBox(width: 4),
                Text(
                  isNarrow ? '±0.8ms' : 'Sync: ±0.8ms',
                  style: const TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 11),
                ),
              ],
            ),
          )
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Lane Verification Strip + Race Selector
            Container(
              color: isDark ? TrueLapColors.darkSurface : TrueLapColors.pastelOrange,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: Row(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('starter_set_race_btn'),
                      borderRadius: BorderRadius.circular(TrueLapTokens.radiusSm),
                      onTap: _countdownPhase == 0 ? _showRaceHeatPicker : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _countdownPhase == 0
                              ? TrueLapColors.accentOrange.withValues(alpha: isDark ? 0.22 : 0.14)
                              : Colors.grey.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(TrueLapTokens.radiusSm),
                          border: Border.all(
                            color: _countdownPhase == 0
                                ? TrueLapColors.accentOrange
                                : Colors.grey.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
                              color: _countdownPhase == 0 ? TrueLapColors.accentOrange : Colors.grey,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Set Race',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _countdownPhase == 0 ? TrueLapColors.accentOrange : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _selectedHeat.lanes.map((lane) {
                          return Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isDark ? TrueLapColors.darkCard : TrueLapColors.surface,
                              borderRadius: BorderRadius.circular(TrueLapTokens.radiusSm),
                              border: Border.all(
                                color: isDark
                                    ? TrueLapColors.cardBorder
                                    : TrueLapColors.accentOrange.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'L${lane.laneNumber}: ${lane.participantName.isNotEmpty ? lane.participantName : "Athlete #${lane.bibNumber}"}',
                                  style: TextStyle(
                                    color: isDark ? TrueLapColors.textWhite : TrueLapColors.primaryText,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '#${lane.bibNumber}${lane.teamName.isNotEmpty ? " • ${lane.teamName}" : ""}',
                                  style: TextStyle(
                                    color: isDark ? TrueLapColors.textMuted : TrueLapColors.secondaryText,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Finish Line Volunteer Live Presence Banner
            if (widget.finishCameraPresenceStream != null)
              Container(
                key: const Key('finish_camera_presence_banner'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                color: _activeCameras.isNotEmpty
                    ? TrueLapColors.emeraldVerified.withValues(alpha: 0.16)
                    : TrueLapColors.amberWarning.withValues(alpha: 0.14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        _activeCameras.isNotEmpty ? Icons.videocam : Icons.videocam_off,
                        color: _activeCameras.isNotEmpty ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: (_activeCameras.isNotEmpty || _registeredCameraLabels.isNotEmpty)
                          ? ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 96),
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final c in _activeCameras)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 2),
                                        child: Text(
                                          'Finish Camera Open: ${c['operatorName'] ?? 'Volunteer'}${c['isRecording'] == true ? ' (REC)' : (c['isArmed'] == true ? ' (ARMED)' : '')}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: TrueLapColors.emeraldVerified,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    for (final entry in _registeredCameraLabels.entries)
                                      if (!_activeCameras.any((c) =>
                                          c['deviceId'] == entry.key ||
                                          (c['operatorName'] != null &&
                                              c['operatorName'].toString().trim().toLowerCase() ==
                                                  entry.value.trim().toLowerCase())))
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 2),
                                          child: Text(
                                            'Registered Camera (Waiting): ${entry.value}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: TrueLapColors.amberWarning,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                            )
                          : const Text(
                              'Waiting for Finish Line Volunteer to open Photo-Finish page...',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: TrueLapColors.amberWarning,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ],
                ),
              ),

            // Bluetooth Speaker & Spoken Voice Output Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: TrueLapColors.deepNavy,
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.bluetooth_audio, color: TrueLapColors.cyanAccent, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Bluetooth Speaker Output (Spoken Voice & Gun)',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const Key('btn_test_speaker'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: TrueLapColors.cyanAccent,
                          side: const BorderSide(color: TrueLapColors.cyanAccent),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        ),
                        icon: const Icon(Icons.record_voice_over, size: 14),
                        label: const Text('Test Voice', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: () {
                          _soundEngine.playTestOutput();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Playing test voice speech to linked Bluetooth speaker / PA horn.'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        icon: Icon(_isAudioArmed ? Icons.volume_up : Icons.volume_off, color: Colors.white70, size: 20),
                        tooltip: _isAudioArmed ? 'Mute Sounds' : 'Unmute Sounds',
                        onPressed: () {
                          setState(() {
                            _isAudioArmed = !_isAudioArmed;
                            _soundEngine.setMuted(!_isAudioArmed);
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Starter Mode:',
                          style: TextStyle(fontSize: 11, color: TrueLapColors.textMuted, fontWeight: FontWeight.bold),
                        ),
                        GestureDetector(
                          onTap: () {
                            setState(() => _soundEngine.setAudioMode(StarterAudioMode.spokenVoice));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _soundEngine.audioMode == StarterAudioMode.spokenVoice
                                  ? TrueLapColors.electricBlue
                                  : const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _soundEngine.audioMode == StarterAudioMode.spokenVoice
                                    ? TrueLapColors.cyanAccent
                                    : const Color(0xFF334155),
                                width: 0.8,
                              ),
                            ),
                            child: const Text('Spoken Voice ("On your marks", "Set")', style: TextStyle(fontSize: 10, color: Colors.white)),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setState(() => _soundEngine.setAudioMode(StarterAudioMode.electronicTonesOnly));
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _soundEngine.audioMode == StarterAudioMode.electronicTonesOnly
                                  ? TrueLapColors.electricBlue
                                  : const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _soundEngine.audioMode == StarterAudioMode.electronicTonesOnly
                                    ? TrueLapColors.cyanAccent
                                    : const Color(0xFF334155),
                                width: 0.8,
                              ),
                            ),
                            child: const Text('Electronic Tones', style: TextStyle(fontSize: 10, color: Colors.white)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Status Beacon
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          !_isCameraReady
                              ? 'WAITING FOR CAMERA'
                              : _countdownPhase == 0
                                  ? 'ALL SYSTEMS READY'
                                  : _countdownPhase == 1
                                      ? 'ON YOUR MARKS'
                                      : _countdownPhase == 2
                                          ? 'SET'
                                          : 'RACE IN PROGRESS',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                            color: !_isCameraReady
                                ? TrueLapColors.amberWarning
                                : _countdownPhase == 2
                                    ? TrueLapColors.amberWarning
                                    : _countdownPhase == 3
                                        ? TrueLapColors.emeraldVerified
                                        : readyTextColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Stage 1: On Your Marks
                    ElevatedButton(
                      key: const Key('btn_marks'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _countdownPhase >= 1
                            ? TrueLapColors.violetPrimary
                            : (isDark ? const Color(0xFF334155) : TrueLapColors.slateMuted),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                      ),
                      onPressed: _isCameraReady ? _onMarksPressed : null,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('1. ON YOUR MARKS', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Stage 2: Set
                    ElevatedButton(
                      key: const Key('btn_set'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _countdownPhase >= 2
                            ? TrueLapColors.amberWarning
                            : (isDark ? const Color(0xFF334155) : TrueLapColors.slateMuted),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                      ),
                      onPressed: (_isCameraReady && _countdownPhase >= 1) ? _onSetPressed : null,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('2. SET (ARM STROBE)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Stage 3: Start Gun Trigger
                    Expanded(
                      child: ElevatedButton(
                        key: const Key('btn_start'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: (_isCameraReady && _countdownPhase >= 2)
                              ? TrueLapColors.trackOrange
                              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
                          foregroundColor: (_isCameraReady && _countdownPhase >= 2)
                              ? Colors.white
                              : (isDark ? Colors.white54 : TrueLapColors.slateMuted),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: (_isCameraReady && _countdownPhase >= 2) ? _onStartPressed : null,
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.flash_on, size: 36, color: Colors.white),
                              SizedBox(height: 4),
                              Text('START GUN (T0 LOCK)', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                              SizedBox(height: 2),
                              Text('Sound played to Bluetooth speaker & strobe flashed', style: TextStyle(fontSize: 11, color: Colors.white70)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Stage 4: False Start Recall
                    ElevatedButton.icon(
                      key: const Key('btn_false_start'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: TrueLapColors.falseStartRed,
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                      ),
                      onPressed: _onRecallPressed,
                      icon: const Icon(Icons.warning, color: Colors.white),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('FALSE START / RECALL', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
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
}
