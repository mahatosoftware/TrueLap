import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/medal_tally_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Event Results, Meet Progress, Medal Tally, and Official Winner Announcement screen.
/// Enforces that only Reviewer-approved results can be announced.
class WinnerAnnouncementDashboard extends StatefulWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final String actorUserId;
  final String actorName;
  final bool canPublish;
  final void Function(WinnerAnnouncement announcement)? onOpenScoreboard;
  final void Function(TournamentEvent event, OfficialResult result)? onGenerateCertificates;

  const WinnerAnnouncementDashboard({
    super.key,
    required this.controller,
    required this.tournament,
    this.actorUserId = 'user_director_01',
    this.actorName = 'Meet Organizer',
    this.canPublish = true,
    this.onOpenScoreboard,
    this.onGenerateCertificates,
  });

  @override
  State<WinnerAnnouncementDashboard> createState() => _WinnerAnnouncementDashboardState();
}

class _WinnerAnnouncementDashboardState extends State<WinnerAnnouncementDashboard> {
  String _tallyView = 'teams'; // 'teams' | 'athletes' | 'gender' | 'category' | 'history'

  @override
  Widget build(BuildContext context) {
    final progress = widget.controller.getMeetProgress(widget.tournament.id);
    final report = widget.controller.getMedalReport(widget.tournament.id);
    final latestTournament = widget.controller.tournaments
            .where((t) => t.id == widget.tournament.id)
            .firstOrNull ??
        widget.tournament;

    final approvedOrAnnounced = <({
      TournamentEvent event,
      TournamentRound round,
      Heat heat,
      ResultReviewRecord record,
      OfficialResult result,
    })>[];

    for (final ev in widget.tournament.events) {
      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          final rec = widget.tournament.reviewRecords[h.id];
          final res = widget.tournament.heatResults[h.id];
          if (rec != null &&
              res != null &&
              (rec.status == MeetRaceStatus.approved || rec.status == MeetRaceStatus.announced)) {
            approvedOrAnnounced.add((
              event: ev,
              round: rd,
              heat: h,
              record: rec,
              result: res,
            ));
          }
        }
      }
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Meet Progress Summary
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.insights_rounded, color: TrueLapColors.cyanAccent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${widget.tournament.name} — Meet Progress',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    Text(
                      '${(progress.completionRatio * 100).round()}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: TrueLapColors.emeraldVerified,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: progress.completionRatio,
                  backgroundColor: TrueLapColors.cardBorder,
                  color: TrueLapColors.emeraldVerified,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _metricChip('Events', '${progress.totalEvents}'),
                    _metricChip('Athletes', '${progress.totalAthletes}'),
                    _metricChip('Races', '${progress.totalRacesGenerated}'),
                    _metricChip('Completed', '${progress.heatsCompleted}'),
                    _metricChip('Awaiting Review', '${progress.awaitingReview}'),
                    _metricChip('Approved', '${progress.approvedResults}'),
                    _metricChip('Announced', '${progress.announcedWinners}'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Approved & Announced Events (Winner Announcement)
        const Text(
          'Official Results & Winner Announcements',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        if (approvedOrAnnounced.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No Reviewer-approved results yet. Results must be approved by a Chief Judge before winners can be announced.',
                style: TextStyle(color: TrueLapColors.textMuted),
              ),
            ),
          )
        else
          ...approvedOrAnnounced.map((item) {
            final ev = item.event;
            final rd = item.round;
            final h = item.heat;
            final rec = item.record;
            final res = item.result;
            final isAnnounced = rec.status == MeetRaceStatus.announced;
            final podium = res.rankings.where((r) => r.status == AthleteStatus.finished).take(3).toList();
            final ann = widget.tournament.announcements[h.id];

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${ev.discipline} ${ev.categoryName} – ${rd.displayName}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                        Chip(
                          label: Text(isAnnounced ? 'ANNOUNCED' : 'APPROVED', style: const TextStyle(fontSize: 11)),
                          backgroundColor: isAnnounced
                              ? TrueLapColors.emeraldVerified.withValues(alpha: 0.2)
                              : TrueLapColors.amberWarning.withValues(alpha: 0.2),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...podium.map((r) {
                      final medal = switch (r.rank) {
                        1 => '1st Place (Gold)',
                        2 => '2nd Place (Silver)',
                        3 => '3rd Place (Bronze)',
                        _ => '${r.rank}th Place',
                      };
                      final mark = ev.isFieldEvent
                          ? '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)} m'
                          : '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)} sec';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Icon(
                              Icons.emoji_events_rounded,
                              size: 18,
                              color: r.rank == 1
                                  ? const Color(0xFFFFD700)
                                  : (r.rank == 2 ? const Color(0xFFC0C0C0) : const Color(0xFFCD7F32)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$medal – ${r.participantName} (${r.teamName}) – $mark',
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!isAnnounced && widget.canPublish)
                          ElevatedButton.icon(
                            key: Key('btn_announce_winners_${h.id}'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: TrueLapColors.emeraldVerified,
                              foregroundColor: Colors.black,
                            ),
                            icon: const Icon(Icons.campaign_rounded, size: 18),
                            label: const Text('ANNOUNCE WINNERS'),
                            onPressed: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final created = await widget.controller.announceWinners(
                                tournamentId: widget.tournament.id,
                                eventId: ev.id,
                                roundId: rd.id,
                                heatId: h.id,
                                actorUserId: widget.actorUserId,
                                actorName: widget.actorName,
                              );
                              if (mounted) {
                                setState(() {});
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text('Winners announced for ${created.eventName} ${created.categoryName}!'),
                                    backgroundColor: TrueLapColors.emeraldVerified,
                                  ),
                                );
                              }
                            },
                          ),
                        if (isAnnounced && ann != null && widget.onOpenScoreboard != null)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.tv_rounded, size: 18),
                            label: const Text('Scoreboard'),
                            onPressed: () => widget.onOpenScoreboard!(ann),
                          ),
                        if (widget.onGenerateCertificates != null)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                            label: const Text('Certificates'),
                            onPressed: () => widget.onGenerateCertificates!(ev, res),
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: const Text('Share'),
                          onPressed: () {
                            final lines = podium.map((r) {
                              final mark = ev.isFieldEvent
                                  ? '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)}m'
                                  : '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)}s';
                              return '${r.rank}. ${r.participantName} (${r.teamName}) - $mark';
                            }).join('\n');
                            Share.share('${widget.tournament.name}\n${ev.discipline} ${ev.categoryName}\n$lines');
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),

        const SizedBox(height: 12),
        // Comprehensive Medal Tally (Teams, Athletes, Gender, Age Category, Revision History)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Tournament Medal Tally (Approved Finals Only)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    Text(
                      latestTournament.medalRankingMode.label,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final tab in const [
                        ('teams', 'Teams'),
                        ('athletes', 'Athletes'),
                        ('gender', 'By Gender'),
                        ('category', 'By Category'),
                        ('history', 'History'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(tab.$2),
                            selected: _tallyView == tab.$1,
                            onSelected: (_) => setState(() => _tallyView = tab.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                if (_tallyView == 'teams')
                  if (report.teamStandings.isEmpty)
                    const Text('No medals awarded yet.', style: TextStyle(color: TrueLapColors.textMuted))
                  else
                    ...report.teamStandings.map((entry) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 13,
                            child: Text('${entry.rank}', style: const TextStyle(fontSize: 11)),
                          ),
                          title: Text(entry.teamName, style: const TextStyle(fontWeight: FontWeight.w600)),
                          trailing: Text(
                            '🥇 ${entry.gold}  🥈 ${entry.silver}  🥉 ${entry.bronze}  (${entry.totalMedals} tot • ${entry.points} pts)',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ))
                else if (_tallyView == 'athletes')
                  if (report.athleteStandings.isEmpty)
                    const Text('No individual medals awarded yet.', style: TextStyle(color: TrueLapColors.textMuted))
                  else
                    ...report.athleteStandings.map((entry) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 13,
                            child: Text('${entry.rank}', style: const TextStyle(fontSize: 11)),
                          ),
                          title: Text('${entry.participantName} (#${entry.bibNumber})',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(entry.teamName, style: const TextStyle(fontSize: 11)),
                          trailing: Text(
                            '🥇 ${entry.gold}  🥈 ${entry.silver}  🥉 ${entry.bronze}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ))
                else if (_tallyView == 'gender')
                  _buildGroupedStandings(report.byGender)
                else if (_tallyView == 'category')
                  _buildGroupedStandings(report.byCategory)
                else if (_tallyView == 'history')
                  if (latestTournament.medalTallyHistory.isEmpty)
                    const Text('No tally revisions recorded.', style: TextStyle(color: TrueLapColors.textMuted))
                  else
                    ...latestTournament.medalTallyHistory.reversed.map((h) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.history_rounded, size: 18),
                          title: Text('${h.eventName} (v${h.resultVersion}) — ${h.reason}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            'By ${h.actorName}\nBefore: ${h.previousSummary}\nAfter: ${h.updatedSummary}',
                            style: const TextStyle(fontSize: 11),
                          ),
                        )),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGroupedStandings(Map<String, List<TeamMedalStanding>> grouped) {
    if (grouped.isEmpty) {
      return const Text('No medals awarded yet.', style: TextStyle(color: TrueLapColors.textMuted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: grouped.entries.map((e) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.key,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: TrueLapColors.electricBlue,
                ),
              ),
              ...e.value.map((s) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${s.rank}. ${s.teamName}'),
                    trailing: Text('🥇 ${s.gold}  🥈 ${s.silver}  🥉 ${s.bronze}  (${s.totalMedals})'),
                  )),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _metricChip(String label, String value) {
    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text('$label: $value', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}
