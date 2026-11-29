import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/scoreboard/display_operator_controller.dart';
import 'package:truelap/features/scoreboard/scoreboard_tv_screen.dart';

class DisplayOperatorScreen extends StatefulWidget {
  final Event event;
  final List<Race> races;
  final List<Heat> heats;
  final List<RankedAthlete> currentRankings;
  final List<Team> teams;
  final FirestoreService firestoreService;

  const DisplayOperatorScreen({
    super.key,
    required this.event,
    required this.races,
    required this.heats,
    required this.currentRankings,
    required this.teams,
    required this.firestoreService,
  });

  @override
  State<DisplayOperatorScreen> createState() => _DisplayOperatorScreenState();
}

class _DisplayOperatorScreenState extends State<DisplayOperatorScreen> {
  late final DisplayOperatorController _controller;
  Race? _selectedRace;
  Heat? _selectedHeat;

  @override
  void initState() {
    super.initState();
    _selectedRace = widget.races.isNotEmpty ? widget.races.first : null;
    _selectedHeat = widget.heats.isNotEmpty ? widget.heats.first : null;

    _controller = DisplayOperatorController(
      firestore: widget.firestoreService,
      initialEvent: widget.event,
    );

    if (_selectedRace != null) _controller.setActiveRace(_selectedRace!);
    if (_selectedHeat != null) _controller.setActiveHeat(_selectedHeat!);

    _controller.addListener(_onControllerUpdate);
  }

  void _onControllerUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerUpdate);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      appBar: AppBar(
        title: const Text('Display Operator Console'),
        actions: [
          IconButton(
            tooltip: 'Open Full TV Screen',
            icon: const Icon(Icons.tv, color: TrueLapColors.cyanAccent),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ScoreboardTvScreen(
                    event: widget.event,
                    race: _selectedRace,
                    heat: _selectedHeat,
                    rankings: widget.currentRankings,
                    teams: widget.teams,
                    screenMode: _controller.screenMode,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status and Event Info Card
            _buildEventHeaderCard(),
            const SizedBox(height: 16),

            // Race & Heat Selector
            _buildSelectorSection(),
            const SizedBox(height: 20),

            // Broadcast Mode Grid
            _buildBroadcastModeSection(),
            const SizedBox(height: 20),

            // Auto-Rotation Playlist Controls
            _buildAutoRotationSection(),
            const SizedBox(height: 20),

            // Live Miniature Preview
            _buildMiniaturePreview(),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildEventHeaderCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TrueLapColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TrueLapColors.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: TrueLapColors.electricBlue.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.cast_connected, color: TrueLapColors.electricBlue, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.event.name,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  'Venue: ${widget.event.venue} • Active Mode: ${_controller.screenMode.name.toUpperCase()}',
                  style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectorSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TrueLapColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TrueLapColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('BROADCAST SOURCE SELECTION', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.1, fontSize: 12, color: TrueLapColors.textMuted)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Race>(
                  initialValue: _selectedRace,
                  decoration: const InputDecoration(
                    labelText: 'Race / Discipline',
                    filled: true,
                    fillColor: TrueLapColors.darkCard,
                    border: OutlineInputBorder(),
                  ),
                  items: widget.races.map((r) => DropdownMenuItem(value: r, child: Text('${r.category} - ${r.discipline}'))).toList(),
                  onChanged: (race) {
                    if (race != null) {
                      setState(() => _selectedRace = race);
                      _controller.setActiveRace(race);
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<Heat>(
                  initialValue: _selectedHeat,
                  decoration: const InputDecoration(
                    labelText: 'Heat',
                    filled: true,
                    fillColor: TrueLapColors.darkCard,
                    border: OutlineInputBorder(),
                  ),
                  items: widget.heats.map((h) => DropdownMenuItem(value: h, child: Text('Heat ${h.heatNumber}'))).toList(),
                  onChanged: (heat) {
                    if (heat != null) {
                      setState(() => _selectedHeat = heat);
                      _controller.setActiveHeat(heat);
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBroadcastModeSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TrueLapColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TrueLapColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('REMOTE SCREEN BROADCAST MODES', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.1, fontSize: 12, color: TrueLapColors.textMuted)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _buildModeButton(DisplayScreenMode.welcome, 'Welcome', Icons.waving_hand, Colors.amber),
              _buildModeButton(DisplayScreenMode.lineup, 'Heat Line-Up', Icons.format_list_numbered, TrueLapColors.cyanAccent),
              _buildModeButton(DisplayScreenMode.runningClock, 'Live Clock', Icons.timer, TrueLapColors.electricBlue),
              _buildModeButton(DisplayScreenMode.heatResults, 'Heat Results', Icons.sports_score, TrueLapColors.emeraldVerified),
              _buildModeButton(DisplayScreenMode.finalists, 'Finalists', Icons.star, Colors.purpleAccent),
              _buildModeButton(DisplayScreenMode.teamLeaderboard, 'Leaderboard', Icons.leaderboard, Colors.deepOrangeAccent),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModeButton(DisplayScreenMode mode, String label, IconData icon, Color color) {
    final isSelected = _controller.screenMode == mode;
    return InkWell(
      onTap: () => _controller.setScreenMode(mode),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 140,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected ? color.withValues(alpha: 0.25) : TrueLapColors.darkCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? color : TrueLapColors.cardBorder,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? color : TrueLapColors.textMuted, size: 28),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? Colors.white : TrueLapColors.textMuted,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAutoRotationSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TrueLapColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TrueLapColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PLAYLIST AUTO-ROTATION', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.1, fontSize: 12, color: TrueLapColors.textMuted)),
                  SizedBox(height: 4),
                  Text('Cycle screens on TV displays automatically', style: TextStyle(fontSize: 13, color: Colors.white70)),
                ],
              ),
              Switch(
                value: _controller.autoRotate,
                activeTrackColor: TrueLapColors.emeraldVerified,
                onChanged: (val) => _controller.toggleAutoRotate(val),
              ),
            ],
          ),
          if (_controller.autoRotate) ...[
            const Divider(color: TrueLapColors.cardBorder, height: 24),
            Row(
              children: [
                Text('Interval: ${_controller.rotationIntervalSeconds}s', style: const TextStyle(fontWeight: FontWeight.bold)),
                Expanded(
                  child: Slider(
                    value: _controller.rotationIntervalSeconds.toDouble(),
                    min: 3,
                    max: 30,
                    divisions: 9,
                    label: '${_controller.rotationIntervalSeconds}s',
                    onChanged: (val) => _controller.setRotationInterval(val.round()),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniaturePreview() {
    return Container(
      decoration: BoxDecoration(
        color: TrueLapColors.darkSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TrueLapColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: TrueLapColors.cardBorder)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.preview, size: 18, color: TrueLapColors.cyanAccent),
                    SizedBox(width: 8),
                    Text('LIVE DISPLAY PREVIEW', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: TrueLapColors.textMuted)),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.redAccent),
                  ),
                  child: const Text('ON AIR', style: TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 260,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
              child: ScoreboardTvScreen(
                event: widget.event,
                race: _selectedRace,
                heat: _selectedHeat,
                rankings: widget.currentRankings,
                teams: widget.teams,
                screenMode: _controller.screenMode,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
