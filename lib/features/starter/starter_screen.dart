import 'dart:async';
import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';

class StarterScreen extends StatefulWidget {
  final Race race;
  final Heat heat;
  final VoidCallback onStartTriggered;
  final VoidCallback onFalseStartAborted;

  const StarterScreen({
    super.key,
    required this.race,
    required this.heat,
    required this.onStartTriggered,
    required this.onFalseStartAborted,
  });

  @override
  State<StarterScreen> createState() => _StarterScreenState();
}

class _StarterScreenState extends State<StarterScreen> {
  int _countdownPhase = 0; // 0 = Idle, 1 = On Your Marks, 2 = Set, 3 = Started
  Timer? _countdownTimer;

  void _onMarksPressed() {
    setState(() => _countdownPhase = 1);
  }

  void _onSetPressed() {
    setState(() => _countdownPhase = 2);
  }

  void _onStartPressed() {
    setState(() => _countdownPhase = 3);
    widget.onStartTriggered();
  }

  void _onRecallPressed() {
    setState(() => _countdownPhase = 0);
    _countdownTimer?.cancel();
    widget.onFalseStartAborted();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.black, // Extreme outdoor contrast
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: Text('${widget.race.category} ${widget.race.discipline} — Heat ${widget.heat.heatNumber}'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: TrueLapColors.emeraldVerified.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: TrueLapColors.emeraldVerified),
            ),
            child: const Row(
              children: [
                Icon(Icons.check_circle, color: TrueLapColors.emeraldVerified, size: 16),
                SizedBox(width: 6),
                Text('Sync: ±0.8ms', style: TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 12)),
              ],
            ),
          )
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Lane Verification Strip
            Container(
              color: const Color(0xFF1E293B),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: widget.heat.lanes.map((lane) {
                    return Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF334155),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'L${lane.laneNumber}: #${lane.bibNumber} (${lane.teamName})',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    );
                  }).toList(),
                ),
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
                      child: Text(
                        _countdownPhase == 0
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
                          color: _countdownPhase == 2
                              ? TrueLapColors.amberWarning
                              : _countdownPhase == 3
                                  ? TrueLapColors.emeraldVerified
                                  : Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Stage 1: On Your Marks
                    ElevatedButton(
                      key: const Key('btn_marks'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _countdownPhase >= 1 ? TrueLapColors.electricBlue : const Color(0xFF334155),
                        padding: const EdgeInsets.symmetric(vertical: 22),
                      ),
                      onPressed: _onMarksPressed,
                      child: const Text('1. ON YOUR MARKS', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 16),

                    // Stage 2: Set
                    ElevatedButton(
                      key: const Key('btn_set'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _countdownPhase >= 2 ? TrueLapColors.amberWarning : const Color(0xFF334155),
                        padding: const EdgeInsets.symmetric(vertical: 22),
                      ),
                      onPressed: _countdownPhase >= 1 ? _onSetPressed : null,
                      child: const Text('2. SET (ARM STROBE)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                    const SizedBox(height: 16),

                    // Stage 3: Start Gun Trigger
                    Expanded(
                      child: ElevatedButton(
                        key: const Key('btn_start'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _countdownPhase >= 2 ? TrueLapColors.emeraldVerified : const Color(0xFF1E293B),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: _countdownPhase >= 2 ? _onStartPressed : null,
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.flash_on, size: 48, color: Colors.white),
                            SizedBox(height: 8),
                            Text('START GUN (T0 LOCK)', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Stage 4: False Start Recall
                    ElevatedButton.icon(
                      key: const Key('btn_false_start'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: TrueLapColors.falseStartRed,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                      onPressed: _onRecallPressed,
                      icon: const Icon(Icons.warning, color: Colors.white),
                      label: const Text('FALSE START / RECALL', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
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
