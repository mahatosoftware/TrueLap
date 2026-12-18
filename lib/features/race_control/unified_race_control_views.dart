import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/core/widgets/truelap_components.dart';
import 'package:truelap/features/timing/timing_engine.dart';

/// Persistent Tournament Context Header displayed across Race Control & Results.
class TournamentContextHeader extends StatelessWidget {
  final TournamentRaceControlController controller;
  final RaceLifecycleState raceState;
  final Future<void> Function(String tournamentId) onSwitchTournament;
  final Future<void> Function(String eventId, String roundId, String heatId) onSelectHeat;

  const TournamentContextHeader({
    super.key,
    required this.controller,
    required this.raceState,
    required this.onSwitchTournament,
    required this.onSelectHeat,
  });

  @override
  Widget build(BuildContext context) {
    final tournament = controller.activeTournament;
    final event = controller.activeEvent;
    final round = controller.activeRound;
    final heat = controller.activeHeat;

    if (tournament == null) return const SizedBox.shrink();

    final orgTournaments = tournament.orgId.isEmpty
        ? controller.tournaments.where((t) => !t.isDeleted).toList()
        : controller.tournaments
            .where((t) => t.orgId == tournament.orgId && !t.isDeleted)
            .toList();

    final statusLabel = raceState.name.toUpperCase();
    final isLive = raceState == RaceLifecycleState.inProgress || raceState == RaceLifecycleState.started;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    final onSurface = theme.colorScheme.onSurface;
    final accentColor = isDark ? TrueLapColors.cyanAccent : TrueLapColors.electricBlue;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: surfaceColor,
        border: Border(
          bottom: BorderSide(
            color: isLive ? TrueLapColors.falseStartRed : (isDark ? TrueLapColors.cardBorder : theme.dividerColor),
            width: isLive ? 1.5 : 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events, color: TrueLapColors.amberWarning, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: PopupMenuButton<String>(
                  key: const Key('btn_switch_tournament_context'),
                  tooltip: 'Switch Tournament',
                  onSelected: onSwitchTournament,
                  itemBuilder: (_) => orgTournaments
                      .map((t) => PopupMenuItem<String>(
                            value: t.id,
                            child: Row(
                              children: [
                                Icon(
                                  t.id == tournament.id ? Icons.radio_button_checked : Icons.radio_button_off,
                                  size: 16,
                                  color: TrueLapColors.cyanAccent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(t.name, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                          ))
                      .toList(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          tournament.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                      Icon(Icons.arrow_drop_down, color: accentColor, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isLive ? TrueLapColors.falseStartRed : TrueLapColors.emeraldVerified).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isLive ? TrueLapColors.falseStartRed : TrueLapColors.emeraldVerified,
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: isLive ? TrueLapColors.falseStartRed : TrueLapColors.emeraldVerified,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (event != null && round != null && heat != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${event.categoryName} — ${event.discipline}',
                  style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 12),
                ),
                Text(
                  '• ${round.displayName} • Heat ${heat.heatNumber}/${round.heats.length}',
                  style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                ),
                PopupMenuButton<List<String>>(
                  key: const Key('btn_switch_heat_context'),
                  tooltip: 'Switch Event / Heat',
                  onSelected: (ids) => onSelectHeat(ids[0], ids[1], ids[2]),
                  itemBuilder: (_) {
                    final items = <PopupMenuEntry<List<String>>>[];
                    for (final ev in tournament.events) {
                      for (final rd in ev.rounds) {
                        for (final h in rd.heats) {
                          items.add(
                            PopupMenuItem<List<String>>(
                              value: [ev.id, rd.id, h.id],
                              child: Text(
                                '${ev.categoryName} • ${ev.discipline} • ${rd.displayName} H${h.heatNumber} (${h.status})',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          );
                        }
                      }
                    }
                    return items;
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: TrueLapColors.electricBlue.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Switch Heat ▾',
                      style: TextStyle(color: accentColor, fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Unified Race Control Workspace (Section 3 & 4).
class RaceControlWorkspaceView extends StatelessWidget {
  final TournamentRaceControlController controller;
  final Race currentRace;
  final Heat currentHeat;
  final List<RankedAthlete> currentRankings;
  final List<DeviceRegistration> registeredDevices;
  final int liveElapsedMillis;
  final bool hasLocalRecordings;
  final VoidCallback onOpenStarter;
  final VoidCallback onOpenPhotoFinish;
  final VoidCallback onOpenDeviceHub;
  final VoidCallback onOpenRecordings;
  final VoidCallback onApproveResults;
  final VoidCallback onNextRace;
  final VoidCallback onEditLanes;
  final VoidCallback? onOpenTournaments;
  final VoidCallback? onOpenScoreboardTv;

  const RaceControlWorkspaceView({
    super.key,
    required this.controller,
    required this.currentRace,
    required this.currentHeat,
    required this.currentRankings,
    required this.registeredDevices,
    required this.liveElapsedMillis,
    required this.hasLocalRecordings,
    required this.onOpenStarter,
    required this.onOpenPhotoFinish,
    required this.onOpenDeviceHub,
    required this.onOpenRecordings,
    required this.onApproveResults,
    required this.onNextRace,
    required this.onEditLanes,
    this.onOpenTournaments,
    this.onOpenScoreboardTv,
  });

  bool _isRoleOnline(TrackDeviceRole role) {
    final now = DateTime.now();
    return registeredDevices.any(
      (d) => d.role == role && d.healthAt(now) == DeviceHealthState.online,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tournament = controller.activeTournament;
    final event = controller.activeEvent;
    final round = controller.activeRound;
    final isLive = currentRace.state == RaceLifecycleState.inProgress || currentRace.state == RaceLifecycleState.started;
    final isApproved = currentRace.state == RaceLifecycleState.approved || currentHeat.status == 'COMPLETED';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    final borderColor = isDark ? TrueLapColors.cardBorder : theme.dividerColor;
    final onSurface = theme.colorScheme.onSurface;
    final accentColor = isDark ? TrueLapColors.cyanAccent : TrueLapColors.electricBlue;

    if (tournament == null || tournament.isClosed || (event == null && currentRace.discipline.isEmpty)) {
      final isClosed = tournament?.isClosed == true;
      final missingRaces = tournament != null && !isClosed && event == null && currentRace.discipline.isEmpty;
      final title = isClosed
          ? 'Tournament is Closed'
          : (missingRaces ? 'No Races Configured' : 'No Active Tournament');
      final message = isClosed
          ? 'Reopen "${tournament!.name}" or switch to an active tournament to operate Race Control.'
          : (missingRaces
              ? 'Add at least one race category and event to "${tournament.name}" before operating Race Control.'
              : 'Set up and activate a tournament to use Race Control.');

      return Center(
        key: const Key('race_control_inactive_gate'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              color: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: borderColor),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isClosed ? Icons.lock_outline : Icons.emoji_events_outlined,
                      size: 48,
                      color: isClosed ? Colors.amber : accentColor,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      title,
                      style: TextStyle(color: onSurface, fontSize: 18, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                    if (onOpenTournaments != null) ...[
                      const SizedBox(height: 18),
                      ElevatedButton.icon(
                        key: const Key('btn_race_control_setup_tournament'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: TrueLapColors.trackOrange,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.arrow_forward, size: 18),
                        label: Text(
                          tournament == null ? 'Set Up Tournament' : 'Go to Tournaments',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onPressed: onOpenTournaments,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A. Race Information & Live Timing Hero Card
          PastelFeatureCard(
            feature: isLive ? TrueLapFeature.liveRaceTiming : TrueLapFeature.raceManagement,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PastelIconBadge.feature(
                      feature: isLive ? TrueLapFeature.liveRaceTiming : TrueLapFeature.raceManagement,
                      size: 38,
                      iconSize: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentRace.discipline.isNotEmpty
                                ? (currentRace.category.isNotEmpty
                                    ? '${currentRace.category} — ${currentRace.discipline}'
                                    : currentRace.discipline)
                                : 'No Active Race Scheduled',
                            style: TextStyle(color: onSurface, fontWeight: FontWeight.w800, fontSize: 16),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${round?.displayName ?? 'Heat'} • Heat ${currentHeat.heatNumber}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: isLive
                          ? 'LIVE'
                          : (isApproved ? 'COMPLETED' : currentRace.state.name.toUpperCase()),
                      color: isLive
                          ? TrueLapColors.freshGreen
                          : (isApproved ? TrueLapColors.secondaryTeal : TrueLapColors.primaryBlue),
                      icon: isLive ? Icons.sensors_rounded : Icons.flag_rounded,
                      compact: true,
                    ),
                  ],
                ),
                if (isLive || liveElapsedMillis > 0) ...[
                  const SizedBox(height: 12),
                  DigitalTimingDisplay(
                    formattedTime: TimingEngine.formatElapsed(liveElapsedMillis),
                    label: isLive ? 'LIVE RACE TIMER' : 'ELAPSED TIME',
                    isLive: isLive,
                    fontSize: 32,
                  ),
                ],
                const SizedBox(height: 12),
                RaceLifecycleStepper(currentState: currentRace.state),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _infoChip(context, Icons.layers_rounded, round?.displayName ?? 'Heat'),
                    _infoChip(context, Icons.tag_rounded, 'Heat ${currentHeat.heatNumber}'),
                    _infoChip(context, Icons.people_rounded, '${currentHeat.lanes.length} Athletes'),
                    _infoChip(context, Icons.straighten_rounded, '${tournament.laneCount} Lanes'),
                    if (event?.scheduledTime != null)
                      _infoChip(context, Icons.schedule_rounded, DateFormat('HH:mm').format(event!.scheduledTime!)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // B. Device Access & Operational Consoles
          Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
              side: BorderSide(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PastelIconBadge.feature(
                        feature: TrueLapFeature.devicesEquipment,
                        size: 34,
                        iconSize: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Device Access & Readiness',
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('card_device_hub'),
                        onPressed: onOpenDeviceHub,
                        icon: const Icon(Icons.hub_rounded, size: 16),
                        label: const Text('Device Hub'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _deviceStatusChip('Starter Device', _isRoleOnline(TrackDeviceRole.starterDevice)),
                      _deviceStatusChip('Finish Line Camera', _isRoleOnline(TrackDeviceRole.finishLineCamera)),
                      _deviceStatusChip('Chief Judge Tablet', _isRoleOnline(TrackDeviceRole.chiefJudgeTablet)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          key: const Key('home_btn_starter'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.accentOrange,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: const Icon(Icons.campaign_rounded),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Open Starter', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          onPressed: onOpenStarter,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          key: const Key('home_btn_photo_finish'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.pink,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: const Icon(Icons.photo_camera_rounded),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Open Photo Finish', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          onPressed: onOpenPhotoFinish,
                        ),
                      ),
                    ],
                  ),
                  if (hasLocalRecordings) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        key: const Key('btn_open_recordings_inline'),
                        onPressed: onOpenRecordings,
                        icon: const Icon(Icons.video_library_rounded, size: 16),
                        label: const Text('View Saved Recordings'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // C. Participant & Lane Information
          Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
              side: BorderSide(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PastelIconBadge.feature(
                        feature: TrueLapFeature.participantsAthletes,
                        size: 34,
                        iconSize: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Lane Assignments',
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ),
                      if (!isLive && !isApproved)
                        TextButton.icon(
                          key: const Key('btn_edit_lanes'),
                          onPressed: onEditLanes,
                          icon: const Icon(Icons.swap_vert_rounded, size: 16),
                          label: const Text('Edit Lanes'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (currentHeat.lanes.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No Athletes Enrolled in Current Heat',
                        style: TextStyle(color: TrueLapColors.textMuted),
                      ),
                    )
                  else
                    ...currentHeat.lanes.map((lane) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: TrueLapColors.softTint(
                              context,
                              TrueLapColors.indigo,
                              lightPastel: TrueLapColors.pastelIndigo,
                            ),
                            child: Text(
                              'L${lane.laneNumber}',
                              style: const TextStyle(
                                color: TrueLapColors.indigo,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(
                            '${lane.participantName} (#${lane.bibNumber})',
                            style: TextStyle(color: onSurface, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            lane.teamName,
                            style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                          ),
                          trailing: StatusBadge(
                            label: lane.status.name.toUpperCase(),
                            color: lane.status == AthleteStatus.dsq
                                ? TrueLapColors.warningRed
                                : TrueLapColors.freshGreen,
                            compact: true,
                          ),
                        )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // D. Heat Results & Chief Judge Approval
          Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
              side: BorderSide(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PastelIconBadge.feature(
                        feature: TrueLapFeature.chiefJudgeConsole,
                        size: 34,
                        iconSize: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Heat Results & Progression',
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ),
                      StatusBadge(
                        label: isApproved ? 'APPROVED' : 'PENDING REVIEW',
                        color: isApproved ? TrueLapColors.freshGreen : TrueLapColors.accentOrange,
                        icon: isApproved ? Icons.verified_rounded : Icons.pending_actions_rounded,
                        compact: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (currentRankings.isEmpty)
                    const Text(
                      'No finish timings recorded for this heat yet. Start the race and adjudicate in Photo Finish.',
                      style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                    )
                  else
                    ...currentRankings.map((r) {
                      final medalColor = r.rank == 1
                          ? TrueLapColors.goldMedal
                          : (r.rank == 2
                              ? TrueLapColors.silverMedal
                              : (r.rank == 3 ? TrueLapColors.bronzeMedal : TrueLapColors.blueGrey));
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 15,
                          backgroundColor: medalColor,
                          child: Text(
                            '${r.rank}',
                            style: TextStyle(
                              color: r.rank <= 3 ? TrueLapColors.deepNavy : Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        title: Text(
                          '${r.participantName} (Lane ${r.laneNumber})',
                          style: TextStyle(
                            color: onSurface,
                            fontSize: 13,
                            fontWeight: r.rank == 1 ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(r.teamName, style: theme.textTheme.bodySmall?.copyWith(fontSize: 11)),
                        trailing: Text(
                          r.formattedTime,
                          style: TextStyle(
                            color: accentColor,
                            fontFamily: 'Courier',
                            fontFeatures: const [FontFeature.tabularFigures()],
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (!isApproved && currentRankings.isNotEmpty)
                        ElevatedButton.icon(
                          key: const Key('btn_approve_heat_results'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.deepTeal,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.verified_rounded, size: 18),
                          label: const Text('Approve Results', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: onApproveResults,
                        ),
                      ElevatedButton.icon(
                        key: const Key('btn_next_race'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: TrueLapColors.primaryBlue,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.skip_next_rounded, size: 18),
                        label: const Text('Next Race', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: onNextRace,
                      ),
                      if (onOpenScoreboardTv != null)
                        OutlinedButton.icon(
                          key: const Key('btn_race_control_scoreboard_tv'),
                          icon: const Icon(Icons.tv_rounded, size: 18),
                          label: const Text('Scoreboard TV', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: onOpenScoreboardTv,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip(BuildContext context, IconData icon, String text) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? TrueLapColors.darkBackground : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isDark ? TrueLapColors.cardBorder : theme.dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: TrueLapColors.textMuted),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 11)),
        ],
      ),
    );
  }

  Widget _deviceStatusChip(String label, bool online) {
    final color = online ? TrueLapColors.emeraldVerified : TrueLapColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '$label: ${online ? 'Online' : 'Offline'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tournaments Management Tab (Section 1 & 7).
class TournamentsWorkspaceView extends StatefulWidget {
  final TournamentRaceControlController controller;
  final VoidCallback onCreateTournamentWizard;
  final Future<void> Function(String tournamentId, String eventId, String roundId, String heatId) onOpenHeatInRaceControl;
  final VoidCallback onOpenParticipantRepository;
  final String activeOrgId;
  final String activeOrgName;
  final VoidCallback? onSwitchOrganization;
  final ValueChanged<Tournament>? onAddCategory;
  final ValueChanged<Tournament>? onAddEvent;
  final ValueChanged<Tournament>? onAddPlayers;
  final void Function(Tournament tournament, TournamentEvent event)? onOpenRaceOfficials;
  final ValueChanged<Tournament>? onOpenBulkOfficials;
  final RaceAssignment? nextAssignment;
  final ValueChanged<RaceAssignment>? onOpenNextAssignment;
  final bool canCreateTournament;
  final String Function(Tournament)? roleLabelForTournament;
  final ValueChanged<Tournament>? onSelectTournament;
  final Future<void> Function(Tournament)? onReopenAndActivateTournament;
  final ValueChanged<Tournament>? onToggleCloseTournament;
  final int pendingJoinCount;
  final VoidCallback? onOpenMembersAndAccess;

  const TournamentsWorkspaceView({
    super.key,
    required this.controller,
    required this.onCreateTournamentWizard,
    required this.onOpenHeatInRaceControl,
    required this.onOpenParticipantRepository,
    this.activeOrgId = '',
    this.activeOrgName = '',
    this.onSwitchOrganization,
    this.onAddCategory,
    this.onAddEvent,
    this.onAddPlayers,
    this.onOpenRaceOfficials,
    this.onOpenBulkOfficials,
    this.nextAssignment,
    this.onOpenNextAssignment,
    this.canCreateTournament = true,
    this.roleLabelForTournament,
    this.onSelectTournament,
    this.onReopenAndActivateTournament,
    this.onToggleCloseTournament,
    this.pendingJoinCount = 0,
    this.onOpenMembersAndAccess,
  });

  @override
  State<TournamentsWorkspaceView> createState() =>
      _TournamentsWorkspaceViewState();
}

class _TournamentsWorkspaceViewState extends State<TournamentsWorkspaceView> {
  String _statusFilter = 'All';
  static const List<String> _filters = [
    'All',
    'Upcoming',
    'Live',
    'Completed',
    'Archived',
  ];

  String _resolveStatus(Tournament t) {
    if (t.isArchived) return 'Archived';
    if (t.status == 'completed') return 'Completed';
    if (t.status == 'live') return 'Live';
    if (t.startDate.isAfter(DateTime.now())) return 'Upcoming';
    return 'Live';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final orgTournaments = (widget.activeOrgId.isNotEmpty
                ? widget.controller.tournaments.where((t) => t.orgId == widget.activeOrgId)
                : widget.controller.tournaments)
            .where((t) => !t.isDeleted)
            .toList();
        final tournaments = orgTournaments.where((t) {
          if (_statusFilter == 'All') return !t.isArchived;
          return _resolveStatus(t) == _statusFilter;
        }).toList();
        final activeId = widget.controller.activeTournament?.id;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    final borderColor = isDark ? TrueLapColors.cardBorder : theme.dividerColor;
    final onSurface = theme.colorScheme.onSurface;
    final accentColor = isDark ? TrueLapColors.cyanAccent : TrueLapColors.electricBlue;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.nextAssignment != null && widget.onOpenNextAssignment != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PastelFeatureCard(
                key: const Key('card_my_next_assignment'),
                feature: TrueLapFeature.raceManagement,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    PastelIconBadge.feature(
                      feature: TrueLapFeature.raceManagement,
                      size: 44,
                      iconSize: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'MY NEXT ASSIGNMENT',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: TrueLapColors.purple,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.nextAssignment!.raceName,
                            style: TextStyle(color: onSurface, fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              RoleChip.fromRoleName(
                                HierarchicalPermissions.raceRoleDisplayName(widget.nextAssignment!.role),
                              ),
                              if (widget.nextAssignment!.scheduledStart != null)
                                Text(
                                  DateFormat('MMM d, h:mm a').format(widget.nextAssignment!.scheduledStart!),
                                  style: theme.textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      key: const Key('btn_open_next_assignment'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: TrueLapColors.accentOrange,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => widget.onOpenNextAssignment!(widget.nextAssignment!),
                      child: const Text('Open Race', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ),
          if (widget.activeOrgId.isNotEmpty || widget.onSwitchOrganization != null)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: TrueLapColors.softTint(
                  context,
                  TrueLapColors.secondaryTeal,
                  lightPastel: TrueLapColors.pastelTeal,
                ),
                borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
                border: Border.all(
                  color: TrueLapColors.softBorder(context, TrueLapColors.secondaryTeal),
                ),
              ),
              child: Row(
                children: [
                  const PastelIconBadge(
                    icon: Icons.business_rounded,
                    accent: TrueLapColors.secondaryTeal,
                    lightPastel: TrueLapColors.pastelTeal,
                    size: 36,
                    iconSize: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.activeOrgName.isNotEmpty
                          ? 'Organization: ${widget.activeOrgName}'
                          : (widget.activeOrgId.isNotEmpty ? 'Organization: ${widget.activeOrgId}' : 'No Organization Selected'),
                      style: TextStyle(color: onSurface, fontWeight: FontWeight.w700, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (widget.pendingJoinCount > 0 && widget.onOpenMembersAndAccess != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        key: const Key('chip_pending_org_requests'),
                        avatar: const Icon(Icons.pending_actions, size: 15, color: TrueLapColors.accentOrange),
                        label: Text(
                          'Requests (${widget.pendingJoinCount})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: TrueLapColors.accentOrange,
                          ),
                        ),
                        backgroundColor: TrueLapColors.softTint(
                          context,
                          TrueLapColors.accentOrange,
                          lightPastel: TrueLapColors.pastelOrange,
                        ),
                        side: BorderSide(color: TrueLapColors.softBorder(context, TrueLapColors.accentOrange)),
                        onPressed: widget.onOpenMembersAndAccess,
                      ),
                    ),
                  if (widget.onSwitchOrganization != null)
                    OutlinedButton(
                      key: const Key('btn_workspace_switch_org'),
                      onPressed: widget.onSwitchOrganization,
                      child: Text(widget.activeOrgId.isNotEmpty ? 'Switch Org' : 'Join / Create Org'),
                    ),
                ],
              ),
            ),
          if (orgTournaments.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: MetricSummaryCard(
                    label: 'Tournaments',
                    value: '${orgTournaments.length}',
                    icon: Icons.emoji_events_rounded,
                    accent: TrueLapColors.primaryBlue,
                    lightPastel: TrueLapColors.pastelBlue,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MetricSummaryCard(
                    label: 'Races',
                    value: '${orgTournaments.fold<int>(0, (sum, t) => sum + t.events.length)}',
                    icon: Icons.directions_run_rounded,
                    accent: TrueLapColors.purple,
                    lightPastel: TrueLapColors.pastelPurple,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MetricSummaryCard(
                    label: 'Athletes',
                    value: '${orgTournaments.fold<int>(0, (sum, t) => sum + t.participants.length)}',
                    icon: Icons.groups_rounded,
                    accent: TrueLapColors.indigo,
                    lightPastel: TrueLapColors.pastelIndigo,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Championships & Tournaments',
                style: TextStyle(color: onSurface, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('btn_open_participants_repo'),
                    onPressed: widget.onOpenParticipantRepository,
                    icon: const Icon(Icons.people, size: 16),
                    label: const Text('Athletes'),
                  ),
                  if (widget.canCreateTournament)
                    ElevatedButton.icon(
                      key: const Key('btn_new_tournament_wizard'),
                      style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.trackOrange, foregroundColor: Colors.white),
                      onPressed: widget.onCreateTournamentWizard,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Tournament', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filters.map((f) {
                final selected = _statusFilter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    key: Key('chip_tournament_filter_${f.toLowerCase()}'),
                    label: Text(f, style: TextStyle(fontSize: 11, color: selected ? Colors.black : onSurface)),
                    selected: selected,
                    selectedColor: TrueLapColors.cyanAccent,
                    onSelected: (_) => setState(() => _statusFilter = f),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          if (tournaments.isEmpty)
            Card(
              color: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
                side: BorderSide(color: borderColor),
              ),
              child: TrueLapEmptyState(
                icon: Icons.emoji_events_rounded,
                accent: TrueLapColors.primaryBlue,
                lightPastel: TrueLapColors.pastelBlue,
                title: 'No tournaments available yet.',
                subtitle: widget.canCreateTournament
                    ? 'Tap "New Tournament" to create your first championship.'
                    : 'You can view available tournaments in this organization, but cannot create or modify them.',
                actionLabel: widget.canCreateTournament ? 'Create Tournament' : null,
                onAction: widget.canCreateTournament ? widget.onCreateTournamentWizard : null,
              ),
            ),
          ...tournaments.map((t) {
            final isActive = t.id == activeId;
            final statusLabel = _resolveStatus(t);
            final roleLabel = widget.roleLabelForTournament != null
                ? widget.roleLabelForTournament!(t)
                : null;
            return Card(
              color: cardBg,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: isActive ? accentColor : borderColor),
              ),
              child: ExpansionTile(
                initiallyExpanded: isActive,
                title: Row(
                  children: [
                    Expanded(
                      child: Text(t.name, style: TextStyle(color: onSurface, fontWeight: FontWeight.bold)),
                    ),
                    if (isActive)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: TrueLapColors.cyanAccent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: TrueLapColors.cyanAccent),
                        ),
                        child: const Text(
                          'ACTIVE',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: TrueLapColors.cyanAccent,
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (t.isArchived ? Colors.amber : TrueLapColors.emeraldVerified).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusLabel.toUpperCase(),
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: t.isArchived ? Colors.amber : TrueLapColors.emeraldVerified,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${DateFormat('MMM d, y').format(t.startDate)} • ${t.venue} • ${t.events.length} Races • ${t.participants.length} Athletes'
                      '${roleLabel != null ? ' • Role: $roleLabel' : ''}',
                      style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                    ),
                    if ((!isActive && !t.isClosed && widget.onSelectTournament != null) ||
                        (t.isClosed && widget.canCreateTournament && widget.onReopenAndActivateTournament != null))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (!isActive && !t.isClosed && widget.onSelectTournament != null)
                              OutlinedButton.icon(
                                key: Key('btn_set_active_tournament_${t.id}'),
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  foregroundColor: accentColor,
                                  side: BorderSide(color: accentColor),
                                ),
                                icon: const Icon(Icons.swap_horiz, size: 15),
                                label: const Text('Set Active & Switch', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                onPressed: () => widget.onSelectTournament!(t),
                              ),
                            if (t.isClosed && widget.canCreateTournament && widget.onReopenAndActivateTournament != null)
                              OutlinedButton.icon(
                                key: Key('btn_reopen_activate_tournament_${t.id}'),
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  foregroundColor: TrueLapColors.emeraldVerified,
                                  side: const BorderSide(color: TrueLapColors.emeraldVerified),
                                ),
                                icon: const Icon(Icons.lock_open, size: 15),
                                label: const Text('Mark Active & Switch', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                onPressed: () => widget.onReopenAndActivateTournament!(t),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
                children: [
                  if (t.categories.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: t.categories
                              .map((c) => Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(c.name, style: const TextStyle(fontSize: 11)),
                                  ))
                              .toList(),
                        ),
                      ),
                    ),
                  ...t.events.map((ev) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${ev.categoryName} — ${ev.discipline}',
                                  style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ),
                              if (!t.isClosed && widget.onOpenRaceOfficials != null)
                                TextButton.icon(
                                  key: Key('btn_race_officials_${ev.id}'),
                                  icon: const Icon(Icons.badge_outlined, size: 15),
                                  label: const Text('Officials', style: TextStyle(fontSize: 11)),
                                  onPressed: () => widget.onOpenRaceOfficials!(t, ev),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              for (final rd in ev.rounds)
                                for (final h in rd.heats)
                                  ActionChip(
                                    avatar: Icon(
                                      h.status == 'COMPLETED' ? Icons.check_circle : Icons.play_arrow,
                                      size: 16,
                                      color: h.status == 'COMPLETED' ? TrueLapColors.emeraldVerified : TrueLapColors.cyanAccent,
                                    ),
                                    label: Text('${rd.displayName} H${h.heatNumber}', style: const TextStyle(fontSize: 11)),
                                    onPressed: () => widget.onOpenHeatInRaceControl(t.id, ev.id, rd.id, h.id),
                                  ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                  if ((!t.isClosed && (widget.onAddCategory != null || widget.onAddEvent != null || widget.onAddPlayers != null)) ||
                      (widget.canCreateTournament && widget.onToggleCloseTournament != null))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!t.isClosed && widget.onAddCategory != null)
                              OutlinedButton.icon(
                                key: Key('btn_add_category_${t.id}'),
                                icon: const Icon(Icons.category_outlined, size: 15),
                                label: const Text('Add Category', style: TextStyle(fontSize: 12)),
                                onPressed: () => widget.onAddCategory!(t),
                              ),
                            if (!t.isClosed && widget.onAddEvent != null)
                              OutlinedButton.icon(
                                key: Key('btn_add_event_${t.id}'),
                                icon: const Icon(Icons.add_road, size: 15),
                                label: const Text('Add Event', style: TextStyle(fontSize: 12)),
                                onPressed: () => widget.onAddEvent!(t),
                              ),
                            if (!t.isClosed && widget.onAddPlayers != null)
                              OutlinedButton.icon(
                                key: Key('btn_add_players_${t.id}'),
                                icon: const Icon(Icons.person_add_outlined, size: 15),
                                label: const Text('Add Players', style: TextStyle(fontSize: 12)),
                                onPressed: () => widget.onAddPlayers!(t),
                              ),
                            if (!t.isClosed && widget.onOpenBulkOfficials != null)
                              OutlinedButton.icon(
                                key: Key('btn_bulk_officials_${t.id}'),
                                icon: const Icon(Icons.groups_outlined, size: 15),
                                label: const Text('Bulk Officials', style: TextStyle(fontSize: 12)),
                                onPressed: () => widget.onOpenBulkOfficials!(t),
                              ),
                            if (widget.canCreateTournament && widget.onToggleCloseTournament != null)
                              OutlinedButton.icon(
                                key: Key('btn_workspace_toggle_close_${t.id}'),
                                icon: Icon(
                                  t.isClosed ? Icons.lock_open : Icons.archive_outlined,
                                  size: 15,
                                  color: t.isClosed ? TrueLapColors.emeraldVerified : Colors.amber,
                                ),
                                label: Text(
                                  t.isClosed ? 'Reopen' : 'Archive',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.isClosed ? TrueLapColors.emeraldVerified : Colors.amber,
                                  ),
                                ),
                                onPressed: () => widget.onToggleCloseTournament!(t),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
      },
    );
  }
}

/// Unified Results Workspace (Section 8).
class UnifiedResultsWorkspaceView extends StatelessWidget {
  final TournamentRaceControlController controller;
  final VoidCallback onOpenPhotoFinishEvidence;
  final VoidCallback onOpenScoreboardTv;

  const UnifiedResultsWorkspaceView({
    super.key,
    required this.controller,
    required this.onOpenPhotoFinishEvidence,
    required this.onOpenScoreboardTv,
  });

  @override
  Widget build(BuildContext context) {
    final tournament = controller.activeTournament;
    final event = controller.activeEvent;
    if (tournament == null) {
      return const TrueLapEmptyState(
        icon: Icons.leaderboard_rounded,
        accent: TrueLapColors.skyBlue,
        lightPastel: TrueLapColors.pastelSkyBlue,
        title: 'No Standings Recorded Yet',
        subtitle: 'Select or create a tournament and complete a race to view official results and medal tallies.',
      );
    }

    final combined = event != null ? controller.combinedEventRankings(tournament.id, event.id) : <RankedAthlete>[];
    final tally = controller.medalTally(tournament.id);
    final qualifiers = event != null
        ? event.rounds.expand((r) => r.qualifiers).toList()
        : const [];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    final onSurface = theme.colorScheme.onSurface;
    final accentColor = isDark ? TrueLapColors.cyanAccent : TrueLapColors.electricBlue;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PastelIconBadge.feature(
                    feature: TrueLapFeature.leaderboardResults,
                    size: 36,
                    iconSize: 19,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Official Results & Medal Tally',
                    style: TextStyle(color: onSurface, fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              OutlinedButton.icon(
                key: const Key('card_scoreboard_tv'),
                onPressed: onOpenScoreboardTv,
                icon: const Icon(Icons.tv_rounded, size: 16),
                label: const Text('Scoreboard TV'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Combined Rankings for Active Event
          Card(
            color: cardBg,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          event != null ? '${event.categoryName} — ${event.discipline} Combined Rankings' : 'Event Rankings',
                          style: TextStyle(color: accentColor, fontWeight: FontWeight.bold),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: onOpenPhotoFinishEvidence,
                        icon: const Icon(Icons.photo_camera, size: 16),
                        label: const Text('Photo Evidence'),
                      ),
                    ],
                  ),
                  if (combined.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('No Standings Recorded Yet', style: TextStyle(color: TrueLapColors.textMuted)),
                    )
                  else
                    ...combined.map((r) {
                      final medalColor = r.rank == 1
                          ? TrueLapColors.goldMedal
                          : (r.rank == 2
                              ? TrueLapColors.silverMedal
                              : (r.rank == 3 ? TrueLapColors.bronzeMedal : TrueLapColors.cardBorder));
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: medalColor,
                          child: Text(
                            '${r.rank}',
                            style: TextStyle(
                              color: r.rank <= 3 ? Colors.black : Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        title: Text(
                          '${r.participantName} (${r.teamName})',
                          style: TextStyle(color: onSurface, fontSize: 13, fontWeight: r.rank == 1 ? FontWeight.bold : FontWeight.w500),
                        ),
                        trailing: Text(
                          r.formattedTime,
                          style: const TextStyle(color: TrueLapColors.emeraldVerified, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Qualified Athletes (Q / q)
          if (qualifiers.isNotEmpty) ...[
            Card(
              color: cardBg,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Qualified Athletes (Q / q)', style: TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ...qualifiers.map((q) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Chip(
                            label: Text(q.qualificationMark, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                            backgroundColor: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
                          ),
                          title: Text('${q.athlete.participantName} (#${q.athlete.bibNumber})', style: TextStyle(color: onSurface, fontSize: 13)),
                          trailing: Text(q.athlete.formattedTime, style: TextStyle(color: accentColor, fontFamily: 'monospace')),
                        )),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Medal Tally
          Card(
            color: cardBg,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tournament Medal Tally', style: TextStyle(color: TrueLapColors.amberWarning, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (tally.isEmpty)
                    const Text('NO RACE RESULTS TO CERTIFY', style: TextStyle(color: TrueLapColors.textMuted))
                  else
                    ...tally.map((entry) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(entry.teamName, style: TextStyle(color: onSurface, fontWeight: FontWeight.bold)),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(
                              spacing: 8,
                              children: [
                                _medalPill('G', entry.gold, TrueLapColors.goldMedal),
                                _medalPill('S', entry.silver, TrueLapColors.silverMedal),
                                _medalPill('B', entry.bronze, TrueLapColors.bronzeMedal),
                              ],
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: TrueLapColors.amberWarning.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${entry.points} pts',
                              style: const TextStyle(color: TrueLapColors.amberWarning, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _medalPill(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        '$label: $count',
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}
