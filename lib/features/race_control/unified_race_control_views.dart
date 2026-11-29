import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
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
    final session = controller.activeSession;

    if (tournament == null) return const SizedBox.shrink();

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
                  itemBuilder: (_) => controller.tournaments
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
            if (session != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Session ID: ${session.raceSessionId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 10, fontFamily: 'monospace'),
                ),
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
                          backgroundColor: TrueLapColors.emeraldVerified,
                          foregroundColor: Colors.black,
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
          // A. Race Information Card
          Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.flag, color: accentColor, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          currentRace.discipline.isNotEmpty
                              ? (currentRace.category.isNotEmpty
                                  ? '${currentRace.category} — ${currentRace.discipline}'
                                  : currentRace.discipline)
                              : 'No Active Race Scheduled',
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      if (isLive)
                        Text(
                          TimingEngine.formatElapsed(liveElapsedMillis),
                          style: const TextStyle(
                            color: TrueLapColors.falseStartRed,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      _infoChip(context, Icons.layers, round?.displayName ?? 'Heat'),
                      _infoChip(context, Icons.tag, 'Heat ${currentHeat.heatNumber}'),
                      _infoChip(context, Icons.people, '${currentHeat.lanes.length} Athletes'),
                      _infoChip(context, Icons.straighten, '${tournament.laneCount} Lanes'),
                      if (event?.scheduledTime != null)
                        _infoChip(context, Icons.schedule, DateFormat('HH:mm').format(event!.scheduledTime!)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // B. Device Access & Readiness
          Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Device Access & Readiness',
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('card_device_hub'),
                        onPressed: onOpenDeviceHub,
                        icon: const Icon(Icons.hub, size: 16),
                        label: const Text('Device Hub'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _deviceStatusChip('Starter Device', _isRoleOnline(TrackDeviceRole.starterDevice)),
                      _deviceStatusChip('Finish Line Camera', _isRoleOnline(TrackDeviceRole.finishLineCamera)),
                      _deviceStatusChip('Chief Judge Tablet', _isRoleOnline(TrackDeviceRole.chiefJudgeTablet)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          key: const Key('home_btn_starter'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.emeraldVerified,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: const Icon(Icons.sports_score),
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
                            backgroundColor: TrueLapColors.electricBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: const Icon(Icons.camera_alt),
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
                        icon: const Icon(Icons.video_library, size: 16),
                        label: const Text('View Saved Recordings'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // C. Participant & Lane Information
          Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lane Assignments',
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                      if (!isLive && !isApproved)
                        TextButton.icon(
                          key: const Key('btn_edit_lanes'),
                          onPressed: onEditLanes,
                          icon: const Icon(Icons.swap_vert, size: 16),
                          label: const Text('Edit Lanes'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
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
                            radius: 14,
                            backgroundColor: TrueLapColors.electricBlue.withValues(alpha: 0.2),
                            child: Text('L${lane.laneNumber}', style: TextStyle(color: accentColor, fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          title: Text(
                            '${lane.participantName} (#${lane.bibNumber})',
                            style: TextStyle(color: onSurface, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            lane.teamName,
                            style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: TrueLapColors.emeraldVerified.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              lane.status.name.toUpperCase(),
                              style: const TextStyle(color: TrueLapColors.emeraldVerified, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // E. Race Results & One-Tap Progression
          Card(
            color: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Heat Results & Progression',
                          style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (isApproved ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isApproved ? 'APPROVED' : 'PENDING REVIEW',
                          style: TextStyle(
                            color: isApproved ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (currentRankings.isEmpty)
                    const Text(
                      'No finish timings recorded for this heat yet. Start the race and adjudicate in Photo Finish.',
                      style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                    )
                  else
                    ...currentRankings.map((r) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 13,
                            backgroundColor: r.rank == 1 ? TrueLapColors.amberWarning : TrueLapColors.cardBorder,
                            child: Text('${r.rank}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 11)),
                          ),
                          title: Text(
                            '${r.participantName} (Lane ${r.laneNumber})',
                            style: TextStyle(color: onSurface, fontSize: 13),
                          ),
                          subtitle: Text(r.teamName, style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11)),
                          trailing: Text(
                            r.formattedTime,
                            style: TextStyle(color: accentColor, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                          ),
                        )),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (!isApproved && currentRankings.isNotEmpty)
                        ElevatedButton.icon(
                          key: const Key('btn_approve_heat_results'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.emeraldVerified,
                            foregroundColor: Colors.black,
                          ),
                          icon: const Icon(Icons.verified, size: 18),
                          label: const Text('Approve Results', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: onApproveResults,
                        ),
                      ElevatedButton.icon(
                        key: const Key('btn_next_race'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: TrueLapColors.electricBlue,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.skip_next, size: 18),
                        label: const Text('Next Race', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: onNextRace,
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
class TournamentsWorkspaceView extends StatelessWidget {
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
  });

  @override
  Widget build(BuildContext context) {
    final tournaments = activeOrgId.isNotEmpty
        ? controller.tournaments.where((t) => t.orgId == activeOrgId).toList()
        : controller.tournaments;
    final activeId = controller.activeTournament?.id;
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
          if (activeOrgId.isNotEmpty || onSwitchOrganization != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Icon(Icons.business_outlined, size: 18, color: accentColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      activeOrgName.isNotEmpty
                          ? 'Organization: $activeOrgName'
                          : (activeOrgId.isNotEmpty ? 'Organization: $activeOrgId' : 'No Organization Selected'),
                      style: TextStyle(color: onSurface, fontWeight: FontWeight.w600, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onSwitchOrganization != null)
                    TextButton(
                      key: const Key('btn_workspace_switch_org'),
                      onPressed: onSwitchOrganization,
                      child: Text(activeOrgId.isNotEmpty ? 'Switch Org' : 'Join / Create Org'),
                    ),
                ],
              ),
            ),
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
                    onPressed: onOpenParticipantRepository,
                    icon: const Icon(Icons.people, size: 16),
                    label: const Text('Athletes'),
                  ),
                  ElevatedButton.icon(
                    key: const Key('btn_new_tournament_wizard'),
                    style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.emeraldVerified, foregroundColor: Colors.black),
                    onPressed: onCreateTournamentWizard,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New Tournament', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (tournaments.isEmpty)
            Card(
              color: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: borderColor),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                child: Column(
                  children: [
                    Icon(Icons.emoji_events_outlined, size: 36, color: accentColor.withValues(alpha: 0.7)),
                    const SizedBox(height: 10),
                    Text(
                      'No championships under this organization yet',
                      style: TextStyle(color: onSurface, fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap "New Tournament" to create your first championship.',
                      style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ...tournaments.map((t) {
            final isActive = t.id == activeId;
            return Card(
              color: cardBg,
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: isActive ? accentColor : borderColor),
              ),
              child: ExpansionTile(
                initiallyExpanded: isActive,
                title: Text(t.name, style: TextStyle(color: onSurface, fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${t.venue} • ${t.categories.length} Categories • ${t.events.length} Events • ${t.participants.length} Athletes',
                  style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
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
                          Text(
                            '${ev.categoryName} — ${ev.discipline}',
                            style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 13),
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
                                    onPressed: () => onOpenHeatInRaceControl(t.id, ev.id, rd.id, h.id),
                                  ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                  if (!t.isClosed && (onAddCategory != null || onAddEvent != null || onAddPlayers != null))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (onAddCategory != null)
                              OutlinedButton.icon(
                                key: Key('btn_add_category_${t.id}'),
                                icon: const Icon(Icons.category_outlined, size: 15),
                                label: const Text('Add Category', style: TextStyle(fontSize: 12)),
                                onPressed: () => onAddCategory!(t),
                              ),
                            if (onAddEvent != null)
                              OutlinedButton.icon(
                                key: Key('btn_add_event_${t.id}'),
                                icon: const Icon(Icons.add_road, size: 15),
                                label: const Text('Add Event', style: TextStyle(fontSize: 12)),
                                onPressed: () => onAddEvent!(t),
                              ),
                            if (onAddPlayers != null)
                              OutlinedButton.icon(
                                key: Key('btn_add_players_${t.id}'),
                                icon: const Icon(Icons.person_add_outlined, size: 15),
                                label: const Text('Add Players', style: TextStyle(fontSize: 12)),
                                onPressed: () => onAddPlayers!(t),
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
      return const Center(child: Text('No Standings Recorded Yet', style: TextStyle(color: TrueLapColors.textMuted)));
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
              Text(
                'Official Results & Medal Tally',
                style: TextStyle(color: onSurface, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              OutlinedButton.icon(
                key: const Key('card_scoreboard_tv'),
                onPressed: onOpenScoreboardTv,
                icon: const Icon(Icons.tv, size: 16),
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
                    ...combined.map((r) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 13,
                            backgroundColor: r.rank <= 3 ? TrueLapColors.amberWarning : TrueLapColors.cardBorder,
                            child: Text('${r.rank}', style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 11)),
                          ),
                          title: Text('${r.participantName} (${r.teamName})', style: TextStyle(color: onSurface, fontSize: 13)),
                          trailing: Text(
                            r.formattedTime,
                            style: const TextStyle(color: TrueLapColors.emeraldVerified, fontFamily: 'monospace', fontWeight: FontWeight.bold),
                          ),
                        )),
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
                          subtitle: Text('G: ${entry.gold}  •  S: ${entry.silver}  •  B: ${entry.bronze}', style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12)),
                          trailing: Text('${entry.points} pts', style: const TextStyle(color: TrueLapColors.amberWarning, fontWeight: FontWeight.bold)),
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
