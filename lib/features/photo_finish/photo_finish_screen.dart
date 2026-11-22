import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/timing/timing_engine.dart';

class PhotoFinishScreen extends StatefulWidget {
  final Race race;
  final Heat heat;
  final Function(List<Lane> confirmedLanes) onAdjudicationSubmitted;

  const PhotoFinishScreen({
    super.key,
    required this.race,
    required this.heat,
    required this.onAdjudicationSubmitted,
  });

  @override
  State<PhotoFinishScreen> createState() => _PhotoFinishScreenState();
}

class _PhotoFinishScreenState extends State<PhotoFinishScreen> {
  int _currentFrame = 1371; // Base frame index around 11.42 seconds @ 120fps
  final int _baseT0Frame = 0;
  final int _fps = 120;
  double _hairlineX = 0.55; // Normalized X coordinate of finish line in viewport

  // Verified crossing states
  final Map<int, bool> _torsoAligned = {3: true, 4: true};

  int get _currentElapsedMillis => ((_currentFrame - _baseT0Frame) * 1000) ~/ _fps;

  void _stepFrames(int delta) {
    setState(() {
      _currentFrame += delta;
      if (_currentFrame < 0) _currentFrame = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('Photo-Finish Review: ${widget.race.discipline} Heat ${widget.heat.heatNumber}'),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${_fps} FPS (8.3ms / frame)',
              style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold, fontSize: 12),
            ),
          )
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Video Viewport Canvas with Draggable Finish Line Hairline
            Expanded(
              flex: 4,
              child: GestureDetector(
                onHorizontalDragUpdate: (details) {
                  setState(() {
                    _hairlineX = (_hairlineX + details.primaryDelta! / MediaQuery.of(context).size.width)
                        .clamp(0.05, 0.95);
                  });
                },
                child: Container(
                  color: const Color(0xFF131B2E),
                  width: double.infinity,
                  child: Stack(
                    children: [
                      // Simulated Track View
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TrackLanesPainter(currentFrame: _currentFrame),
                        ),
                      ),

                      // Movable Finish-Line Hairline
                      Positioned(
                        left: MediaQuery.of(context).size.width * _hairlineX,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          width: 2,
                          color: TrueLapColors.falseStartRed,
                          child: const Center(
                            child: Icon(Icons.drag_indicator, color: TrueLapColors.falseStartRed, size: 20),
                          ),
                        ),
                      ),

                      // Timecode Overlay Box
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.85),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: TrueLapColors.electricBlue),
                          ),
                          child: Text(
                            'Timecode: ${TimingEngine.formatElapsed(_currentElapsedMillis)} | Frame: #$_currentFrame',
                            style: TrueLapTheme.timingDisplay(fontSize: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Frame Navigation Control Strip
            Container(
              color: const Color(0xFF1E293B),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(
                    key: const Key('btn_prev_5f'),
                    onPressed: () => _stepFrames(-5),
                    child: const Text('-5f'),
                  ),
                  ElevatedButton(
                    key: const Key('btn_prev_1f'),
                    onPressed: () => _stepFrames(-1),
                    child: const Text('-1f'),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${TimingEngine.formatElapsed(_currentElapsedMillis)}s',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                  ElevatedButton(
                    key: const Key('btn_next_1f'),
                    onPressed: () => _stepFrames(1),
                    child: const Text('+1f'),
                  ),
                  ElevatedButton(
                    key: const Key('btn_next_5f'),
                    onPressed: () => _stepFrames(5),
                    child: const Text('+5f'),
                  ),
                ],
              ),
            ),

            // Confirmed Torso Crossings Table
            Expanded(
              flex: 3,
              child: Container(
                color: const Color(0xFF0F172A),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'ATHLETE TORSO CROSSING VERIFICATION (WA RULE 164.2)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: TrueLapColors.textMuted,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView(
                        children: [
                          _buildAthleteAlignmentRow(lane: 3, bib: '104', name: 'Aryan Sharma', time: '11.428s'),
                          _buildAthleteAlignmentRow(lane: 4, bib: '108', name: 'Dev Patel', time: '11.436s'),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      key: const Key('btn_submit_adjudication'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: TrueLapColors.emeraldVerified,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      onPressed: () {
                        widget.onAdjudicationSubmitted(widget.heat.lanes);
                      },
                      child: const Text(
                        'SUBMIT PHOTO-FINISH ORDER TO REFEREE',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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

  Widget _buildAthleteAlignmentRow({
    required int lane,
    required String bib,
    required String name,
    required String time,
  }) {
    final isChecked = _torsoAligned[lane] ?? false;

    return Card(
      color: const Color(0xFF1E293B),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: TrueLapColors.electricBlue,
          child: Text('L$lane', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        ),
        title: Text('#$bib — $name', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('Crossing: $time (Torso Plane Verified)', style: const TextStyle(fontSize: 12)),
        trailing: Checkbox(
          value: isChecked,
          activeColor: TrueLapColors.emeraldVerified,
          onChanged: (val) {
            setState(() {
              _torsoAligned[lane] = val ?? false;
            });
          },
        ),
      ),
    );
  }
}

class _TrackLanesPainter extends CustomPainter {
  final int currentFrame;
  _TrackLanesPainter({required this.currentFrame});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;

    // Draw horizontal track lane dividers
    final laneHeight = size.height / 8;
    for (int i = 1; i < 8; i++) {
      canvas.drawLine(Offset(0, i * laneHeight), Offset(size.width, i * laneHeight), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TrackLanesPainter oldDelegate) =>
      oldDelegate.currentFrame != currentFrame;
}
