import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';

class ScoreboardTvScreen extends StatelessWidget {
  final Event event;
  final Race race;
  final Heat heat;
  final List<RankedAthlete> rankings;
  final bool isOfficial;

  const ScoreboardTvScreen({
    super.key,
    required this.event,
    required this.race,
    required this.heat,
    required this.rankings,
    this.isOfficial = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Header Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: TrueLapColors.electricBlue,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'TRUELAP LIVE',
                          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5, fontSize: 16),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        event.name.toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: TrueLapColors.textMuted),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isOfficial ? TrueLapColors.emeraldVerified.withOpacity(0.2) : TrueLapColors.amberWarning.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isOfficial ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning),
                    ),
                    child: Text(
                      isOfficial ? 'OFFICIAL RESULT — APPROVED' : 'PROVISIONAL — UNDER REVIEW',
                      style: TextStyle(
                        color: isOfficial ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Discipline & Category Title
              Text(
                '${race.category} — ${race.discipline} (Heat ${heat.heatNumber})',
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white),
              ),
              const SizedBox(height: 16),

              // Rankings Table Header
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFF334155), width: 2)),
                ),
                child: const Row(
                  children: [
                    SizedBox(width: 80, child: Text('RANK', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                    SizedBox(width: 60, child: Text('LANE', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                    SizedBox(width: 80, child: Text('BIB', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                    Expanded(flex: 3, child: Text('ATHLETE', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                    Expanded(flex: 2, child: Text('TEAM / HOUSE', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                    SizedBox(width: 160, child: Text('TIME', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                    SizedBox(width: 80, child: Text('PTS', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                  ],
                ),
              ),

              // Rankings List
              Expanded(
                child: ListView.builder(
                  itemCount: rankings.length,
                  itemBuilder: (context, index) {
                    final athlete = rankings[index];
                    return _buildRankRow(athlete);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRankRow(RankedAthlete athlete) {
    Color rankColor = Colors.white;
    Widget? medalIcon;

    if (athlete.rank == 1) {
      rankColor = TrueLapColors.goldMedal;
      medalIcon = const Icon(Icons.emoji_events, color: TrueLapColors.goldMedal, size: 22);
    } else if (athlete.rank == 2) {
      rankColor = TrueLapColors.silverMedal;
      medalIcon = const Icon(Icons.military_tech, color: TrueLapColors.silverMedal, size: 22);
    } else if (athlete.rank == 3) {
      rankColor = TrueLapColors.bronzeMedal;
      medalIcon = const Icon(Icons.military_tech, color: TrueLapColors.bronzeMedal, size: 22);
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        color: athlete.rank == 1 ? TrueLapColors.goldMedal.withOpacity(0.08) : const Color(0xFF131B2E),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Row(
              children: [
                if (medalIcon != null) medalIcon,
                if (medalIcon != null) const SizedBox(width: 6),
                Text(
                  athlete.rank > 0 ? '${athlete.rank}' : '-',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: rankColor),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 60,
            child: Text('L${athlete.laneNumber}', style: const TextStyle(fontSize: 16, color: TrueLapColors.textMuted)),
          ),
          SizedBox(
            width: 80,
            child: Text('#${athlete.bibNumber}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          Expanded(
            flex: 3,
            child: Text(
              athlete.participantName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              athlete.teamName,
              style: const TextStyle(fontSize: 16, color: TrueLapColors.textMuted),
            ),
          ),
          SizedBox(
            width: 160,
            child: Text(
              athlete.formattedTime,
              textAlign: TextAlign.right,
              style: TrueLapTheme.timingDisplay(fontSize: 22, color: rankColor),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              '+${athlete.points}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: TrueLapColors.emeraldVerified),
            ),
          ),
        ],
      ),
    );
  }
}
