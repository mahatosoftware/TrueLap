import 'package:flutter/material.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/medal_tally_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Tournament Organizer Dashboard summarizing live registration, heat, review,
/// announcement KPIs, current medal tally, and quick module navigation.
class OrganizerDashboardScreen extends StatelessWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final VoidCallback? onOpenParticipants;
  final VoidCallback? onOpenEvents;
  final VoidCallback? onOpenRaceEntries;
  final VoidCallback? onOpenHeatManagement;
  final VoidCallback? onOpenRaceControl;
  final VoidCallback? onOpenReviewCenter;
  final VoidCallback? onOpenMedalTally;

  const OrganizerDashboardScreen({
    super.key,
    required this.controller,
    required this.tournament,
    this.onOpenParticipants,
    this.onOpenEvents,
    this.onOpenRaceEntries,
    this.onOpenHeatManagement,
    this.onOpenRaceControl,
    this.onOpenReviewCenter,
    this.onOpenMedalTally,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final t = controller.tournaments
                .where((item) => item.id == tournament.id)
                .firstOrNull ??
            tournament;
        final progress = controller.getMeetProgress(t.id);
        final report = MedalTallyService.buildReport(t);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.dashboard_rounded,
                            color: TrueLapColors.electricBlue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            t.competitionType,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${t.venue} • Age Ref: ${t.effectiveAgeReferenceDate.toIso8601String().split('T').first} • ${t.trackConfig.laneCount} Lanes',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: progress.completionRatio,
                      color: TrueLapColors.emeraldVerified,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Meet Completion: ${(progress.completionRatio * 100).round()}% (${progress.heatsCompleted}/${progress.totalRacesGenerated} races)',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 11 KPI Grid
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _kpiTile(context, 'Athletes', '${progress.totalAthletes}',
                    Icons.groups_rounded, TrueLapColors.electricBlue),
                _kpiTile(context, 'Teams', '${progress.totalTeams}',
                    Icons.school_rounded, TrueLapColors.indigo),
                _kpiTile(context, 'Events', '${progress.totalEvents}',
                    Icons.event_note_rounded, TrueLapColors.cyanAccent),
                _kpiTile(context, 'Registrations', '${progress.totalEventRegistrations}',
                    Icons.how_to_reg_rounded, TrueLapColors.freshGreen),
                _kpiTile(context, 'Awaiting Heats', '${progress.eventsAwaitingHeatGeneration}',
                    Icons.hourglass_empty_rounded, TrueLapColors.amberWarning),
                _kpiTile(context, 'Ready Events', '${progress.eventsReadyForCompetition}',
                    Icons.flag_rounded, TrueLapColors.electricBlue),
                _kpiTile(context, 'Races Completed', '${progress.heatsCompleted}',
                    Icons.check_circle_outline_rounded, TrueLapColors.emeraldVerified),
                _kpiTile(context, 'Awaiting Review', '${progress.awaitingReview}',
                    Icons.rate_review_outlined, TrueLapColors.amberWarning),
                _kpiTile(context, 'Approved', '${progress.approvedResults}',
                    Icons.verified_outlined, TrueLapColors.emeraldVerified),
                _kpiTile(context, 'Announced', '${progress.announcedWinners}',
                    Icons.campaign_rounded, TrueLapColors.indigo),
              ],
            ),
            const SizedBox(height: 16),

            // Quick Navigation Actions
            Text(
              'Tournament Modules',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onOpenParticipants != null)
                  ActionChip(
                    avatar: const Icon(Icons.groups_rounded, size: 18),
                    label: const Text('Participants'),
                    onPressed: onOpenParticipants,
                  ),
                if (onOpenEvents != null)
                  ActionChip(
                    avatar: const Icon(Icons.event_rounded, size: 18),
                    label: const Text('Events'),
                    onPressed: onOpenEvents,
                  ),
                if (onOpenRaceEntries != null)
                  ActionChip(
                    avatar: const Icon(Icons.how_to_reg_rounded, size: 18),
                    label: const Text('Race Entries'),
                    onPressed: onOpenRaceEntries,
                  ),
                if (onOpenHeatManagement != null)
                  ActionChip(
                    avatar: const Icon(Icons.format_list_numbered_rounded, size: 18),
                    label: const Text('Heat Management'),
                    onPressed: onOpenHeatManagement,
                  ),
                if (onOpenRaceControl != null)
                  ActionChip(
                    avatar: const Icon(Icons.sports_rounded, size: 18),
                    label: const Text('Race Control'),
                    onPressed: onOpenRaceControl,
                  ),
                if (onOpenReviewCenter != null)
                  ActionChip(
                    avatar: const Icon(Icons.gavel_rounded, size: 18),
                    label: const Text('Review Center'),
                    onPressed: onOpenReviewCenter,
                  ),
                if (onOpenMedalTally != null)
                  ActionChip(
                    avatar: const Icon(Icons.emoji_events_rounded, size: 18),
                    label: const Text('Medal Tally'),
                    onPressed: onOpenMedalTally,
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Current Medal Tally Preview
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
                            'Current Medal Tally (Approved Finals Only)',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (onOpenMedalTally != null)
                          TextButton(
                            onPressed: onOpenMedalTally,
                            child: const Text('View Full'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (report.teamStandings.isEmpty)
                      const Text(
                        'No approved final results yet.',
                        style: TextStyle(color: TrueLapColors.textMuted),
                      )
                    else
                      ...report.teamStandings.take(5).map((s) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              radius: 13,
                              child: Text('${s.rank}',
                                  style: const TextStyle(fontSize: 11)),
                            ),
                            title: Text(s.teamName,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            trailing: Text(
                              '🥇 ${s.gold}  🥈 ${s.silver}  🥉 ${s.bronze}  (${s.totalMedals} total • ${s.points} pts)',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          )),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _kpiTile(
    BuildContext context,
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return SizedBox(
      width: 148,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
