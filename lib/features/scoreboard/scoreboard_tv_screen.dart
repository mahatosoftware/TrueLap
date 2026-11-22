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
    final screenWidth = MediaQuery.of(context).size.width;
    final isCompact = screenWidth < 700;
    final horizontalPadding = isCompact ? 16.0 : (screenWidth < 1000 ? 24.0 : 32.0);
    final verticalPadding = isCompact ? 16.0 : 24.0;

    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: verticalPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Header Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: TrueLapColors.electricBlue,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            screenWidth < 500 ? 'LIVE' : 'TRUELAP LIVE',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              letterSpacing: screenWidth < 500 ? 0.8 : 1.2,
                              fontSize: screenWidth < 500 ? 11 : 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            event.name.toUpperCase(),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: isCompact ? 13 : 16,
                              color: TrueLapColors.textMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isOfficial ? TrueLapColors.emeraldVerified.withValues(alpha: 0.2) : TrueLapColors.amberWarning.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: isOfficial ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isOfficial
                              ? (screenWidth < 500 ? 'OFFICIAL' : 'OFFICIAL RESULT — APPROVED')
                              : (screenWidth < 500 ? 'PROVISIONAL' : 'PROVISIONAL — UNDER REVIEW'),
                          style: TextStyle(
                            color: isOfficial ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning,
                            fontWeight: FontWeight.w900,
                            fontSize: isCompact ? 11 : 13,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Discipline & Category Title
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${race.category} — ${race.discipline} (Heat ${heat.heatNumber})',
                  style: TextStyle(
                    fontSize: isCompact ? 22 : 32,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                ),
              ),
              const SizedBox(height: 16),

              // Rankings Table Header & List
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final minTableWidth = constraints.maxWidth < 750 ? 750.0 : constraints.maxWidth;
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: minTableWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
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
                    );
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
        color: athlete.rank == 1 ? TrueLapColors.goldMedal.withValues(alpha: 0.08) : const Color(0xFF131B2E),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Row(
              children: [
                if (medalIcon != null) ...[
                  medalIcon,
                  const SizedBox(width: 6),
                ],
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    athlete.rank > 0 ? '${athlete.rank}' : '-',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: rankColor),
                  ),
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
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              athlete.teamName,
              style: const TextStyle(fontSize: 15, color: TrueLapColors.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 160,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                athlete.formattedTime,
                textAlign: TextAlign.right,
                style: TrueLapTheme.timingDisplay(fontSize: 22, color: rankColor),
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '+${athlete.points}',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: TrueLapColors.emeraldVerified),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
