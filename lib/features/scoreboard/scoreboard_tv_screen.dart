import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';

class ScoreboardTvScreen extends StatelessWidget {
  final Event event;
  final Race? race;
  final Heat? heat;
  final List<RankedAthlete> rankings;
  final List<Team> teams;
  final DisplayScreenMode screenMode;
  final bool isOfficial;
  final int elapsedMillis;
  final Stream<List<OfficialResult>>? officialResultsStream;

  const ScoreboardTvScreen({
    super.key,
    required this.event,
    this.race,
    this.heat,
    this.rankings = const [],
    this.teams = const [],
    this.screenMode = DisplayScreenMode.heatResults,
    this.isOfficial = true,
    this.elapsedMillis = 0,
    this.officialResultsStream,
  });

  @override
  Widget build(BuildContext context) {
    if (officialResultsStream == null) {
      return _buildScaffold(context, rankings, isOfficial);
    }
    return StreamBuilder<List<OfficialResult>>(
      stream: officialResultsStream,
      builder: (context, snapshot) {
        final remoteResults = snapshot.data ?? const <OfficialResult>[];
        OfficialResult? matching;
        if (remoteResults.isNotEmpty) {
          final heatId = heat?.id;
          matching = (heatId != null && heatId.isNotEmpty)
              ? remoteResults.where((r) => r.heatId == heatId).firstOrNull
              : null;
          matching ??= remoteResults.last;
        }
        final effectiveRankings =
            (matching != null && matching.rankings.isNotEmpty)
                ? matching.rankings
                : rankings;
        final effectiveOfficial =
            isOfficial || (matching != null && matching.isPublished);
        return _buildScaffold(context, effectiveRankings, effectiveOfficial);
      },
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    List<RankedAthlete> effectiveRankings,
    bool effectiveOfficial,
  ) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isCompact = screenWidth < 700;
    final horizontalPadding = isCompact ? 16.0 : (screenWidth < 1000 ? 24.0 : 32.0);
    final verticalPadding = isCompact ? 16.0 : 24.0;

    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: verticalPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Header Bar
              _buildTopHeader(context, screenWidth, isCompact, effectiveOfficial),
              const SizedBox(height: 12),

              // Discipline & Category Title
              _buildSubHeader(isCompact),
              const SizedBox(height: 16),

              // Screen Mode Content
              Expanded(
                child: _buildScreenContent(context, isCompact, effectiveRankings),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader(
    BuildContext context,
    double screenWidth,
    bool isCompact,
    bool effectiveOfficial,
  ) {
    return Row(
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
              color: effectiveOfficial ? TrueLapColors.emeraldVerified.withValues(alpha: 0.2) : TrueLapColors.amberWarning.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: effectiveOfficial ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _getStatusBadgeText(screenWidth, effectiveOfficial),
                style: TextStyle(
                  color: effectiveOfficial ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning,
                  fontWeight: FontWeight.w900,
                  fontSize: isCompact ? 11 : 13,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _getStatusBadgeText(double screenWidth, bool effectiveOfficial) {
    switch (screenMode) {
      case DisplayScreenMode.welcome:
        return 'OFFICIAL VENUE BROADCAST';
      case DisplayScreenMode.lineup:
        return 'OFFICIAL HEAT START LIST';
      case DisplayScreenMode.runningClock:
        return 'LIVE PRECISION TRACK TIMING';
      case DisplayScreenMode.finalists:
        return 'QUALIFIED FINALISTS';
      case DisplayScreenMode.teamLeaderboard:
      case DisplayScreenMode.medalTable:
        return 'OFFICIAL TEAM STANDINGS';
      case DisplayScreenMode.heatResults:
      case DisplayScreenMode.consolidatedResults:
      default:
        return effectiveOfficial
            ? (screenWidth < 500 ? 'OFFICIAL' : 'OFFICIAL RESULT — APPROVED')
            : (screenWidth < 500 ? 'PROVISIONAL' : 'PROVISIONAL — UNDER REVIEW');
    }
  }

  Widget _buildSubHeader(bool isCompact) {
    String title = '';
    if (screenMode == DisplayScreenMode.welcome) {
      title = '${event.name} — ${event.venue}';
    } else if (screenMode == DisplayScreenMode.teamLeaderboard || screenMode == DisplayScreenMode.medalTable) {
      title = 'Overall Team Standings & Medal Tally';
    } else if (race != null) {
      title = '${race!.category} — ${race!.discipline}';
      if (heat != null) {
        title += ' (Heat ${heat!.heatNumber})';
      }
    } else {
      title = event.name;
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: TextStyle(
          fontSize: isCompact ? 22 : 32,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
        maxLines: 1,
      ),
    );
  }

  Widget _buildScreenContent(
    BuildContext context,
    bool isCompact,
    List<RankedAthlete> effectiveRankings,
  ) {
    switch (screenMode) {
      case DisplayScreenMode.welcome:
        return _buildWelcomeView(isCompact);
      case DisplayScreenMode.lineup:
        return _buildLineUpView(isCompact);
      case DisplayScreenMode.runningClock:
        return _buildRunningClockView(isCompact);
      case DisplayScreenMode.finalists:
        return _buildFinalistsView(isCompact);
      case DisplayScreenMode.teamLeaderboard:
      case DisplayScreenMode.medalTable:
        return _buildTeamLeaderboardView(isCompact);
      case DisplayScreenMode.heatResults:
      case DisplayScreenMode.consolidatedResults:
      default:
        return _buildRankingsTable(isCompact: isCompact, rows: effectiveRankings);
    }
  }

  Widget _buildWelcomeView(bool isCompact) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.emoji_events, size: isCompact ? 64 : 96, color: TrueLapColors.goldMedal),
          const SizedBox(height: 20),
          Text(
            event.name,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: isCompact ? 28 : 42,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '📍 ${event.venue}',
            style: TextStyle(
              fontSize: isCompact ? 16 : 22,
              color: TrueLapColors.textMuted,
            ),
          ),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF131D31),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: TrueLapColors.electricBlue.withValues(alpha: 0.3)),
            ),
            child: const Text(
              'POWERED BY TRUELAP MULTI-CAMERA TIMING ENGINE',
              style: TextStyle(
                fontSize: 14,
                letterSpacing: 1.5,
                fontWeight: FontWeight.bold,
                color: TrueLapColors.electricBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLineUpView(bool isCompact) {
    final lanes = heat?.lanes ?? [];
    if (lanes.isEmpty) {
      return const Center(child: Text('No lane entries configured for this heat', style: TextStyle(color: TrueLapColors.textMuted)));
    }

    return ListView.separated(
      itemCount: lanes.length,
      separatorBuilder: (_, _) => const Divider(color: Color(0xFF1E293B), height: 1),
      itemBuilder: (context, index) {
        final lane = lanes[index];
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          color: index.isEven ? const Color(0xFF0F172A).withValues(alpha: 0.5) : Colors.transparent,
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: TrueLapColors.electricBlue.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: TrueLapColors.electricBlue),
                ),
                alignment: Alignment.center,
                child: Text('L${lane.laneNumber}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
              const SizedBox(width: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('#${lane.bibNumber}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: TrueLapColors.goldMedal)),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 3,
                child: Text(
                  lane.participantName,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    if (lane.teamColorHex != null)
                      Container(
                        width: 12,
                        height: 12,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: Color(int.parse(lane.teamColorHex!.replaceFirst('#', '0xFF'))),
                          shape: BoxShape.circle,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        lane.teamName,
                        style: const TextStyle(fontSize: 16, color: TrueLapColors.textMuted),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRunningClockView(bool isCompact) {
    final seconds = (elapsedMillis / 1000).floor();
    final millis = elapsedMillis % 1000;
    final mins = (seconds / 60).floor();
    final remSecs = seconds % 60;
    final formatted = '${mins.toString().padLeft(2, '0')}:${remSecs.toString().padLeft(2, '0')}.${(millis ~/ 10).toString().padLeft(2, '0')}';

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 32 : 64, vertical: isCompact ? 24 : 40),
            decoration: BoxDecoration(
              color: const Color(0xFF0B132B),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: TrueLapColors.electricBlue, width: 3),
              boxShadow: [
                BoxShadow(color: TrueLapColors.electricBlue.withValues(alpha: 0.3), blurRadius: 30, spreadRadius: 4),
              ],
            ),
            child: Text(
              formatted,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: isCompact ? 54 : 96,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 4.0,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 16),
              SizedBox(width: 8),
              Text(
                'LIVE ACCREDITED SYNCHRONIZED CLOCK',
                style: TextStyle(letterSpacing: 1.5, fontWeight: FontWeight.bold, color: TrueLapColors.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFinalistsView(bool isCompact) {
    return _buildRankingsTable(isCompact: isCompact, showQualificationBadge: true);
  }

  Widget _buildTeamLeaderboardView(bool isCompact) {
    final sortedTeams = List<Team>.from(teams)..sort((a, b) => b.totalPoints.compareTo(a.totalPoints));
    if (sortedTeams.isEmpty) {
      return const Center(child: Text('No team results registered yet', style: TextStyle(color: TrueLapColors.textMuted)));
    }

    return ListView.separated(
      itemCount: sortedTeams.length,
      separatorBuilder: (_, _) => const Divider(color: Color(0xFF1E293B), height: 1),
      itemBuilder: (context, index) {
        final team = sortedTeams[index];
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          color: index.isEven ? const Color(0xFF0F172A).withValues(alpha: 0.5) : Colors.transparent,
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: index == 0 ? TrueLapColors.goldMedal : (index == 1 ? TrueLapColors.silverMedal : (index == 2 ? TrueLapColors.bronzeMedal : Colors.white)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: Color(int.parse(team.colorHex.replaceFirst('#', '0xFF'))),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  team.name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
              Row(
                children: [
                  _buildMedalPill('🥇', team.goldCount),
                  const SizedBox(width: 8),
                  _buildMedalPill('🥈', team.silverCount),
                  const SizedBox(width: 8),
                  _buildMedalPill('🥉', team.bronzeCount),
                  const SizedBox(width: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: TrueLapColors.emeraldVerified),
                    ),
                    child: Text(
                      '${team.totalPoints} PTS',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: TrueLapColors.emeraldVerified, fontSize: 16),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMedalPill(String emoji, int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text('$emoji $count', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildRankingsTable({
    required bool isCompact,
    bool showQualificationBadge = false,
    List<RankedAthlete>? rows,
  }) {
    final tableRows = rows ?? rankings;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minTableWidth = constraints.maxWidth < 750 ? 750.0 : constraints.maxWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: minTableWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: Color(0xFF334155), width: 2)),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 80, child: Text('RANK', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                      const SizedBox(width: 60, child: Text('LANE', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                      const SizedBox(width: 80, child: Text('BIB', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                      const Expanded(flex: 3, child: Text('ATHLETE', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                      const Expanded(flex: 2, child: Text('TEAM / HOUSE', style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                      if (showQualificationBadge)
                        const SizedBox(width: 60, child: Text('QUAL', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                      const SizedBox(width: 160, child: Text('TIME', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                      const SizedBox(width: 80, child: Text('POINTS', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.textMuted))),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: tableRows.length,
                    separatorBuilder: (_, _) => const Divider(color: Color(0xFF1E293B), height: 1),
                    itemBuilder: (context, index) {
                      final athlete = tableRows[index];
                      return _buildRankRow(athlete, index, showQualificationBadge);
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

  Widget _buildRankRow(RankedAthlete athlete, int index, bool showQualificationBadge) {
    Color rankColor = Colors.white;
    Widget? medalIcon;

    if (athlete.rank == 1) {
      rankColor = TrueLapColors.goldMedal;
      medalIcon = const Icon(Icons.emoji_events, color: TrueLapColors.goldMedal, size: 24);
    } else if (athlete.rank == 2) {
      rankColor = TrueLapColors.silverMedal;
      medalIcon = const Icon(Icons.emoji_events, color: TrueLapColors.silverMedal, size: 24);
    } else if (athlete.rank == 3) {
      rankColor = TrueLapColors.bronzeMedal;
      medalIcon = const Icon(Icons.emoji_events, color: TrueLapColors.bronzeMedal, size: 24);
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      color: index.isEven ? const Color(0xFF0F172A).withValues(alpha: 0.5) : Colors.transparent,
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
          if (showQualificationBadge)
            SizedBox(
              width: 60,
              child: Center(
                child: athlete.qualificationMark != null && athlete.qualificationMark!.isNotEmpty
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: athlete.qualificationMark == 'Q'
                              ? TrueLapColors.emeraldVerified.withValues(alpha: 0.2)
                              : TrueLapColors.electricBlue.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: athlete.qualificationMark == 'Q' ? TrueLapColors.emeraldVerified : TrueLapColors.electricBlue,
                          ),
                        ),
                        child: Text(
                          athlete.qualificationMark!,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: athlete.qualificationMark == 'Q' ? TrueLapColors.emeraldVerified : TrueLapColors.electricBlue,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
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
