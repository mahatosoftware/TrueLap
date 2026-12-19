import 'package:flutter/material.dart';
import 'package:truelap/core/constants/athletics_catalogue.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/race_scheduler_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Simplified, large-control Race Conducting Dashboard for trackside officials.
/// Focuses on the active race/heat with minimal taps and delegates timing
/// to the untouched Starter / Photo-Finish modules or manual/field entry.
class RaceConductingDashboard extends StatefulWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final List<DeviceRegistration> registeredDevices;
  final String actorUserId;
  final String actorName;
  final bool canConductRace;
  final bool canStartRace;
  final bool canCaptureResults;
  final VoidCallback? onOpenStarter;
  final VoidCallback? onOpenPhotoFinish;
  final VoidCallback? onOpenReviewQueue;
  final VoidCallback? onOpenWinnerAnnouncement;

  const RaceConductingDashboard({
    super.key,
    required this.controller,
    required this.tournament,
    this.registeredDevices = const [],
    this.actorUserId = 'user_official_01',
    this.actorName = 'Race Official',
    this.canConductRace = true,
    this.canStartRace = true,
    this.canCaptureResults = true,
    this.onOpenStarter,
    this.onOpenPhotoFinish,
    this.onOpenReviewQueue,
    this.onOpenWinnerAnnouncement,
  });

  @override
  State<RaceConductingDashboard> createState() => _RaceConductingDashboardState();
}

class _RaceConductingDashboardState extends State<RaceConductingDashboard> {
  TournamentEvent? get _event => widget.controller.activeEvent ??
      (widget.tournament.events.isNotEmpty ? widget.tournament.events.first : null);
  TournamentRound? get _round => widget.controller.activeRound ??
      (_event != null && _event!.rounds.isNotEmpty ? _event!.rounds.first : null);
  Heat? get _heat => widget.controller.activeHeat ??
      (_round != null && _round!.heats.isNotEmpty ? _round!.heats.first : null);

  MeetRaceStatus _currentStatus(Heat heat) {
    final rec = widget.tournament.reviewRecords[heat.id];
    if (rec != null) return rec.status;
    if (heat.workflowStatus != null) return MeetRaceStatus.fromString(heat.workflowStatus);
    if (heat.status == 'COMPLETED') return MeetRaceStatus.completed;
    if (heat.status == 'IN_PROGRESS') return MeetRaceStatus.inProgress;
    return MeetRaceStatus.ready;
  }

  ({TournamentEvent event, TournamentRound round, Heat heat})? _nextScheduledRace() {
    final currentHeatId = _heat?.id;
    bool passedCurrent = currentHeatId == null;
    for (final ev in widget.tournament.events) {
      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          if (h.id == currentHeatId) {
            passedCurrent = true;
            continue;
          }
          if (passedCurrent && h.status != 'COMPLETED') {
            return (event: ev, round: rd, heat: h);
          }
        }
      }
    }
    return null;
  }

  Color _statusColor(MeetRaceStatus s) {
    switch (s) {
      case MeetRaceStatus.draft:
        return TrueLapColors.textMuted;
      case MeetRaceStatus.ready:
        return TrueLapColors.electricBlue;
      case MeetRaceStatus.called:
        return TrueLapColors.cyanAccent;
      case MeetRaceStatus.inProgress:
        return TrueLapColors.accentOrange;
      case MeetRaceStatus.completed:
        return TrueLapColors.amberWarning;
      case MeetRaceStatus.awaitingReview:
        return TrueLapColors.amberWarning;
      case MeetRaceStatus.correctionRequested:
        return TrueLapColors.falseStartRed;
      case MeetRaceStatus.approved:
      case MeetRaceStatus.announced:
        return TrueLapColors.emeraldVerified;
    }
  }

  Future<void> _setStatus(MeetRaceStatus next) async {
    final ev = _event;
    final rd = _round;
    final h = _heat;
    if (ev == null || rd == null || h == null) return;
    try {
      await widget.controller.updateHeatWorkflowStatus(
        tournamentId: widget.tournament.id,
        eventId: ev.id,
        roundId: rd.id,
        heatId: h.id,
        status: next,
        actorUserId: widget.actorUserId,
        actorName: widget.actorName,
      );
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _showManualResultsDialog() async {
    final ev = _event;
    final rd = _round;
    final h = _heat;
    if (ev == null || rd == null || h == null) return;

    if (ev.isFieldEvent) {
      await _showFieldEventResultsDialog(ev, rd, h);
      return;
    }

    final existing = widget.tournament.heatResults[h.id];
    final timeCtrls = <String, TextEditingController>{};
    final statuses = <String, AthleteStatus>{};
    final remarks = <String, TextEditingController>{};

    for (final lane in h.lanes) {
      final prev = existing?.rankings.where((r) => r.bibNumber == lane.bibNumber).firstOrNull;
      timeCtrls[lane.participantId] = TextEditingController(
        text: (prev != null && prev.elapsedMillis > 0)
            ? (prev.elapsedMillis / 1000.0).toStringAsFixed(2)
            : '',
      );
      statuses[lane.participantId] = prev?.status ?? AthleteStatus.finished;
      remarks[lane.participantId] = TextEditingController(text: prev?.remark ?? '');
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Record Results — ${ev.discipline} H${h.heatNumber}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: h.lanes.map((lane) {
                  final st = statuses[lane.participantId] ?? AthleteStatus.finished;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lane ${lane.laneNumber} • #${lane.bibNumber} ${lane.participantName} (${lane.teamName})',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  key: Key('manual_time_${lane.bibNumber}'),
                                  controller: timeCtrls[lane.participantId],
                                  enabled: st == AthleteStatus.finished,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Time (sec)',
                                    hintText: '11.82',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: DropdownButtonFormField<AthleteStatus>(
                                  initialValue: st,
                                  isDense: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Status',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: const [
                                    DropdownMenuItem(value: AthleteStatus.finished, child: Text('Finished')),
                                    DropdownMenuItem(value: AthleteStatus.dns, child: Text('DNS')),
                                    DropdownMenuItem(value: AthleteStatus.dnf, child: Text('DNF')),
                                    DropdownMenuItem(value: AthleteStatus.dsq, child: Text('DQ')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setDialogState(() => statuses[lane.participantId] = v);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: remarks[lane.participantId],
                            decoration: const InputDecoration(
                              labelText: 'Remarks (Optional)',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton.icon(
              key: const Key('btn_submit_results_for_review'),
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                foregroundColor: Colors.black,
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Submit for Review'),
              onPressed: () async {
                final rawList = <RankedAthlete>[];
                for (final lane in h.lanes) {
                  final st = statuses[lane.participantId] ?? AthleteStatus.finished;
                  final sec = double.tryParse(timeCtrls[lane.participantId]!.text.trim()) ?? 0.0;
                  final ms = st == AthleteStatus.finished ? (sec * 1000).round() : 0;
                  final rmk = remarks[lane.participantId]!.text.trim();
                  rawList.add(
                    RankedAthlete(
                      rank: 0,
                      laneNumber: lane.laneNumber,
                      bibNumber: lane.bibNumber,
                      participantName: lane.participantName,
                      teamName: lane.teamName,
                      elapsedMillis: ms,
                      formattedTime: st == AthleteStatus.finished ? '${sec.toStringAsFixed(2)}s' : st.name.toUpperCase(),
                      status: st,
                      remark: rmk.isEmpty ? null : rmk,
                    ),
                  );
                }
                rawList.sort((a, b) {
                  if (a.status != AthleteStatus.finished && b.status == AthleteStatus.finished) return 1;
                  if (a.status == AthleteStatus.finished && b.status != AthleteStatus.finished) return -1;
                  if (a.elapsedMillis <= 0 && b.elapsedMillis > 0) return 1;
                  if (b.elapsedMillis <= 0 && a.elapsedMillis > 0) return -1;
                  return a.elapsedMillis.compareTo(b.elapsedMillis);
                });
                final ranked = [
                  for (int i = 0; i < rawList.length; i++) rawList[i].copyWith(rank: i + 1),
                ];

                final result = OfficialResult(
                  id: 'res_${h.id}',
                  raceId: ev.id,
                  heatId: h.id,
                  version: 1,
                  rankings: ranked,
                  refereeUserId: widget.actorUserId,
                  refereeSignature: widget.actorName,
                  signedAt: DateTime.now(),
                  isPublished: false,
                );
                Navigator.of(ctx).pop();
                await widget.controller.submitResultsForReview(
                  tournamentId: widget.tournament.id,
                  eventId: ev.id,
                  roundId: rd.id,
                  heatId: h.id,
                  result: result,
                  actorUserId: widget.actorUserId,
                  actorName: widget.actorName,
                );
                if (mounted) {
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Results submitted for Chief Judge / Reviewer approval.'),
                      backgroundColor: TrueLapColors.emeraldVerified,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showFieldEventResultsDialog(TournamentEvent ev, TournamentRound rd, Heat h) async {
    final isVertical = ev.discipline.toLowerCase().contains('high jump') ||
        ev.discipline.toLowerCase().contains('pole vault') ||
        AthleticsCatalogue.events.any(
          (t) =>
              t.name.toLowerCase() == ev.discipline.toLowerCase() &&
              t.fieldScoringMode == FieldScoringMode.verticalHeightProgression,
        );
    if (isVertical) {
      await _showVerticalHeightConsole(ev, rd, h);
      return;
    }
    final existingRec = widget.tournament.reviewRecords[h.id];
    final attemptsCount = ev.defaultAttempts.clamp(1, 6);
    final ctrls = <String, List<TextEditingController>>{};
    final statuses = <String, AthleteStatus>{};

    for (final lane in h.lanes) {
      final prev = existingRec?.fieldEntries
          .where((e) => e.participantId == lane.participantId)
          .firstOrNull;
      statuses[lane.participantId] = prev?.status ?? AthleteStatus.finished;
      ctrls[lane.participantId] = List.generate(attemptsCount, (i) {
        final att = (prev != null && i < prev.attempts.length) ? prev.attempts[i] : null;
        return TextEditingController(
          text: att?.isFoul == true
              ? 'X'
              : (att?.markMeters != null ? att!.markMeters!.toStringAsFixed(2) : ''),
        );
      });
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Field Attempts — ${ev.discipline}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: h.lanes.map((lane) {
                  final list = ctrls[lane.participantId]!;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${lane.bibNumber} ${lane.participantName} (${lane.teamName})',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: List.generate(attemptsCount, (i) {
                              return SizedBox(
                                width: 88,
                                child: TextField(
                                  key: Key('field_attempt_${lane.bibNumber}_${i + 1}'),
                                  controller: list[i],
                                  decoration: InputDecoration(
                                    labelText: 'Att ${i + 1} (m)',
                                    hintText: '5.42 / X',
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton.icon(
              key: const Key('btn_submit_field_results'),
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                foregroundColor: Colors.black,
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Submit for Review'),
              onPressed: () async {
                final entries = <FieldResultEntry>[];
                for (final lane in h.lanes) {
                  final list = ctrls[lane.participantId]!;
                  final attempts = <FieldAttempt>[];
                  for (int i = 0; i < list.length; i++) {
                    final raw = list[i].text.trim().toUpperCase();
                    if (raw == 'X' || raw == 'FOUL') {
                      attempts.add(FieldAttempt(attemptNumber: i + 1, isFoul: true));
                    } else if (raw == '-') {
                      attempts.add(FieldAttempt(attemptNumber: i + 1, isPass: true));
                    } else {
                      final m = double.tryParse(raw);
                      if (m != null) {
                        attempts.add(FieldAttempt(attemptNumber: i + 1, markMeters: m));
                      }
                    }
                  }
                  entries.add(FieldResultEntry(
                    participantId: lane.participantId,
                    participantName: lane.participantName,
                    bibNumber: lane.bibNumber,
                    teamName: lane.teamName,
                    attempts: attempts,
                    status: statuses[lane.participantId] ?? AthleteStatus.finished,
                  ));
                }
                final officialRes = TournamentRaceControlController.buildFieldEventOfficialResult(
                  raceId: ev.id,
                  heatId: h.id,
                  entries: entries,
                );
                Navigator.of(ctx).pop();
                await widget.controller.submitResultsForReview(
                  tournamentId: widget.tournament.id,
                  eventId: ev.id,
                  roundId: rd.id,
                  heatId: h.id,
                  result: officialRes,
                  fieldEntries: entries,
                  actorUserId: widget.actorUserId,
                  actorName: widget.actorName,
                );
                if (mounted) {
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Field results submitted for review.'),
                      backgroundColor: TrueLapColors.emeraldVerified,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showVerticalHeightConsole(TournamentEvent ev, TournamentRound rd, Heat h) async {
    final heightCtrl = TextEditingController(text: '1.50');
    final Map<String, List<VerticalBarAttempt>> athleteHeights = {
      for (final l in h.lanes) l.participantId: [],
    };
    final List<double> barHeights = [1.40, 1.45, 1.50];
    for (final l in h.lanes) {
      athleteHeights[l.participantId] = barHeights
          .map((bh) => VerticalBarAttempt(heightMeters: bh, outcomes: []))
          .toList();
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Height Progression — ${ev.discipline}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540, maxHeight: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: heightCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Add Bar Height (m)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          final val = double.tryParse(heightCtrl.text.trim());
                          if (val != null && !barHeights.contains(val)) {
                            setDialogState(() {
                              barHeights.add(val);
                              barHeights.sort();
                              for (final l in h.lanes) {
                                athleteHeights[l.participantId]!.add(
                                  VerticalBarAttempt(heightMeters: val, outcomes: []),
                                );
                                athleteHeights[l.participantId]!
                                    .sort((a, b) => a.heightMeters.compareTo(b.heightMeters));
                              }
                            });
                          }
                        },
                        child: const Text('Add Height'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...h.lanes.map((lane) {
                    final list = athleteHeights[lane.participantId]!;
                    final entry = VerticalEventEntry(
                      participantId: lane.participantId,
                      participantName: lane.participantName,
                      bibNumber: lane.bibNumber,
                      teamName: lane.teamName,
                      heights: list,
                    );
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '#${lane.bibNumber} ${lane.participantName}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ),
                                Text(
                                  entry.isEliminated
                                      ? 'OUT (${entry.highestClearedMeters.toStringAsFixed(2)}m)'
                                      : 'Best: ${entry.highestClearedMeters.toStringAsFixed(2)}m',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: entry.isEliminated
                                        ? TrueLapColors.falseStartRed
                                        : TrueLapColors.emeraldVerified,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: list.map((bar) {
                                return ActionChip(
                                  label: Text(
                                    '${bar.heightMeters.toStringAsFixed(2)}m: ${bar.outcomes.isEmpty ? '—' : bar.outcomes.join('')}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onPressed: entry.isEliminated
                                      ? null
                                      : () {
                                          setDialogState(() {
                                            final idx = list.indexWhere((b) => b.heightMeters == bar.heightMeters);
                                            final current = list[idx].outcomes;
                                            final nextOutcome = current.isEmpty
                                                ? 'O'
                                                : (current.last == 'O'
                                                    ? 'X'
                                                    : (current.last == 'X' ? '-' : 'O'));
                                            final updated = List<String>.from(current);
                                            if (updated.length < 3) {
                                              updated.add(nextOutcome);
                                            } else {
                                              updated[updated.length - 1] = nextOutcome;
                                            }
                                            list[idx] = VerticalBarAttempt(
                                              heightMeters: bar.heightMeters,
                                              outcomes: updated,
                                            );
                                          });
                                        },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton.icon(
              key: const Key('btn_submit_vertical_results'),
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                foregroundColor: Colors.black,
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Submit for Review'),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final entries = h.lanes
                    .map((l) => VerticalEventEntry(
                          participantId: l.participantId,
                          participantName: l.participantName,
                          bibNumber: l.bibNumber,
                          teamName: l.teamName,
                          heights: athleteHeights[l.participantId] ?? const [],
                        ))
                    .toList();
                final res = TournamentRaceControlController.buildVerticalEventOfficialResult(
                  raceId: ev.id,
                  heatId: h.id,
                  entries: entries,
                );
                Navigator.of(ctx).pop();
                await widget.controller.submitResultsForReview(
                  tournamentId: widget.tournament.id,
                  eventId: ev.id,
                  roundId: rd.id,
                  heatId: h.id,
                  result: res,
                  actorUserId: widget.actorUserId,
                  actorName: widget.actorName,
                );
                if (mounted) {
                  setState(() {});
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('Height progression submitted for Chief Judge approval.'),
                      backgroundColor: TrueLapColors.emeraldVerified,
                    ),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showLaneEditorDialog() async {
    final ev = _event;
    final rd = _round;
    final h = _heat;
    if (ev == null || rd == null || h == null) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Lane & Heat Assignments — Heat ${h.heatNumber}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (h.isLocked)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Heat assignments are locked. Unlock to edit lanes or move athletes.',
                      style: TextStyle(color: TrueLapColors.amberWarning, fontSize: 12),
                    ),
                  ),
                ...h.lanes.map((lane) {
                  return ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 14,
                      child: Text('${lane.laneNumber}', style: const TextStyle(fontSize: 12)),
                    ),
                    title: Text('#${lane.bibNumber} ${lane.participantName}'),
                    subtitle: Text(lane.teamName),
                    trailing: h.isLocked
                        ? const Icon(Icons.lock_outline, size: 16)
                        : PopupMenuButton<String>(
                            icon: const Icon(Icons.swap_vert),
                            onSelected: (val) async {
                              Navigator.of(ctx).pop();
                              if (val.startsWith('lane_')) {
                                final newLane = int.parse(val.substring(5));
                                await widget.controller.reassignAthleteLane(
                                  tournamentId: widget.tournament.id,
                                  eventId: ev.id,
                                  roundId: rd.id,
                                  heatId: h.id,
                                  participantId: lane.participantId,
                                  newLaneNumber: newLane,
                                  actorUserId: widget.actorUserId,
                                  actorName: widget.actorName,
                                );
                              } else if (val.startsWith('heat_')) {
                                final toHeatId = val.substring(5);
                                await widget.controller.moveAthleteBetweenHeats(
                                  tournamentId: widget.tournament.id,
                                  eventId: ev.id,
                                  roundId: rd.id,
                                  participantId: lane.participantId,
                                  fromHeatId: h.id,
                                  toHeatId: toHeatId,
                                  actorUserId: widget.actorUserId,
                                  actorName: widget.actorName,
                                );
                              }
                              if (mounted) setState(() {});
                            },
                            itemBuilder: (_) => [
                              for (int l = 1; l <= widget.tournament.trackConfig.laneCount; l++)
                                if (l != lane.laneNumber)
                                  PopupMenuItem(value: 'lane_$l', child: Text('Move to Lane $l')),
                              for (final otherHeat in rd.heats)
                                if (otherHeat.id != h.id)
                                  PopupMenuItem(
                                    value: 'heat_${otherHeat.id}',
                                    child: Text('Move to Heat ${otherHeat.heatNumber}'),
                                  ),
                            ],
                          ),
                  );
                }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            icon: Icon(h.isLocked ? Icons.lock_open : Icons.lock),
            label: Text(h.isLocked ? 'Unlock Heat' : 'Lock Heat'),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await widget.controller.setHeatLock(
                tournamentId: widget.tournament.id,
                eventId: ev.id,
                roundId: rd.id,
                heatId: h.id,
                locked: !h.isLocked,
                actorUserId: widget.actorUserId,
                actorName: widget.actorName,
              );
              if (mounted) setState(() {});
            },
          ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Done')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ev = _event;
    final rd = _round;
    final h = _heat;

    if (ev == null || rd == null || h == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No races scheduled yet. Add events in the Meet Workspace.'),
        ),
      );
    }

    final status = _currentStatus(h);
    final statusCol = _statusColor(status);
    final nextRace = _nextScheduledRace();
    final reviewRec = widget.tournament.reviewRecords[h.id];
    final readiness = RaceSchedulerService.validateRaceReadiness(
      tournament: widget.tournament,
      event: ev,
      round: rd,
      heat: h,
      registeredDevices: widget.registeredDevices,
      currentOfficialId: widget.actorUserId,
    );
    final queue = RaceSchedulerService.buildRaceQueue(widget.tournament);
    final restConflicts = RaceSchedulerService.detectAthleteRestConflicts(widget.tournament);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Active Race Hero Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Race Programme Queue (${queue.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 6),
                ...queue.take(8).map((q) {
                  final isCurrent = q.heat.id == h.id;
                  return ListTile(
                    dense: true,
                    selected: isCurrent,
                    leading: CircleAvatar(
                      radius: 14,
                      child: Text(q.raceCode, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                    title: Text('${q.event.categoryName} ${q.event.discipline} — Heat ${q.heat.heatNumber}'),
                    subtitle: Text('${q.trackLabel} • ${q.queueStatus.label}', style: const TextStyle(fontSize: 11)),
                    onTap: () async {
                      await widget.controller.selectRaceSession(
                        tournamentId: widget.tournament.id,
                        eventId: q.event.id,
                        roundId: q.round.id,
                        heatId: q.heat.id,
                        forceSwitch: true,
                      );
                      if (mounted) setState(() {});
                    },
                  );
                }),
              ],
            ),
          ),
        ),
        if (restConflicts.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Athlete Schedule / Rest Warnings',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: TrueLapColors.amberWarning),
                  ),
                  const SizedBox(height: 6),
                  ...restConflicts.take(5).map((c) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.warning_amber_rounded, color: TrueLapColors.amberWarning, size: 18),
                        title: Text('${c.participantName}: ${c.gapMinutes}m gap'),
                        subtitle: Text('${c.firstEventLabel} → ${c.secondEventLabel}', style: const TextStyle(fontSize: 11)),
                      )),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          color: isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${ev.categoryName} • ${ev.discipline}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    Container(
                      key: const Key('race_conducting_status_badge'),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusCol.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: statusCol),
                      ),
                      child: Text(
                        status.label.toUpperCase(),
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusCol),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${rd.displayName} — Heat ${h.heatNumber} of ${rd.heats.length} • ${h.lanes.length} Athletes',
                  style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                ),
                if (reviewRec?.status == MeetRaceStatus.correctionRequested &&
                    reviewRec?.reviewReason != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: TrueLapColors.falseStartRed.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: TrueLapColors.falseStartRed),
                    ),
                    child: Text(
                      'Correction Requested by ${reviewRec!.reviewerName ?? 'Reviewer'}: ${reviewRec.reviewReason}',
                      style: const TextStyle(color: TrueLapColors.falseStartRed, fontWeight: FontWeight.w600, fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                // Primary Large Official Controls (Role-gated)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (widget.canConductRace) ...[
                      ElevatedButton.icon(
                        key: const Key('btn_call_athletes'),
                        onPressed: () => _setStatus(MeetRaceStatus.called),
                        icon: const Icon(Icons.campaign_outlined),
                        label: const Text('Call Athletes'),
                      ),
                      ElevatedButton.icon(
                        key: const Key('btn_confirm_lanes'),
                        onPressed: _showLaneEditorDialog,
                        icon: Icon(h.isLocked ? Icons.lock : Icons.view_column_outlined),
                        label: Text(h.isLocked ? 'Lanes Locked' : 'Confirm Lanes'),
                      ),
                    ],
                    if (widget.canStartRace)
                      ElevatedButton.icon(
                        key: const Key('btn_conduct_start_race'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: TrueLapColors.accentOrange,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: readiness.isReady
                            ? () {
                                if (widget.onOpenStarter != null) {
                                  widget.onOpenStarter!();
                                } else {
                                  _setStatus(MeetRaceStatus.inProgress);
                                }
                              }
                            : null,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Start Race'),
                      ),
                    if (widget.canCaptureResults && !ev.isFieldEvent && widget.onOpenPhotoFinish != null)
                      ElevatedButton.icon(
                        key: const Key('btn_conduct_photo_finish'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: TrueLapColors.cyanAccent,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: widget.onOpenPhotoFinish,
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Photo Finish'),
                      ),
                    if (widget.canCaptureResults)
                      ElevatedButton.icon(
                        key: const Key('btn_record_results'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: TrueLapColors.emeraldVerified,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: _showManualResultsDialog,
                        icon: const Icon(Icons.edit_note_rounded),
                        label: Text(ev.isFieldEvent ? 'Record Field Attempts' : 'Record & Submit Results'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                // Pre-Start Readiness Strip
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: readiness.checks.map((c) {
                    return Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        c.passed ? Icons.check_circle : Icons.error_outline,
                        size: 14,
                        color: c.passed ? TrueLapColors.emeraldVerified : TrueLapColors.falseStartRed,
                      ),
                      label: Text('${c.label}: ${c.detail}', style: const TextStyle(fontSize: 11)),
                    );
                  }).toList(),
                ),
                if (status == MeetRaceStatus.awaitingReview && widget.onOpenReviewQueue != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: widget.onOpenReviewQueue,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Open Reviewer Queue'),
                  ),
                ],
                if (status == MeetRaceStatus.approved && widget.onOpenWinnerAnnouncement != null) ...[
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    key: const Key('btn_proceed_announce_winners'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.amberWarning,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: widget.onOpenWinnerAnnouncement,
                    icon: const Icon(Icons.emoji_events_rounded),
                    label: const Text('ANNOUNCE WINNERS'),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Participating Athletes & Lanes
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Race Programme Queue (${queue.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 6),
                ...queue.take(8).map((q) {
                  final isCurrent = q.heat.id == h.id;
                  return ListTile(
                    dense: true,
                    selected: isCurrent,
                    leading: CircleAvatar(
                      radius: 14,
                      child: Text(q.raceCode, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                    title: Text('${q.event.categoryName} ${q.event.discipline} — Heat ${q.heat.heatNumber}'),
                    subtitle: Text('${q.trackLabel} • ${q.queueStatus.label}', style: const TextStyle(fontSize: 11)),
                    onTap: () async {
                      await widget.controller.selectRaceSession(
                        tournamentId: widget.tournament.id,
                        eventId: q.event.id,
                        roundId: q.round.id,
                        heatId: q.heat.id,
                        forceSwitch: true,
                      );
                      if (mounted) setState(() {});
                    },
                  );
                }),
              ],
            ),
          ),
        ),
        if (restConflicts.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Athlete Schedule / Rest Warnings',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: TrueLapColors.amberWarning),
                  ),
                  const SizedBox(height: 6),
                  ...restConflicts.take(5).map((c) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.warning_amber_rounded, color: TrueLapColors.amberWarning, size: 18),
                        title: Text('${c.participantName}: ${c.gapMinutes}m gap'),
                        subtitle: Text('${c.firstEventLabel} → ${c.secondEventLabel}', style: const TextStyle(fontSize: 11)),
                      )),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ev.isFieldEvent ? 'Competitors (${h.lanes.length})' : 'Assigned Lanes (${h.lanes.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 8),
                if (h.lanes.isEmpty)
                  const Text('No athletes assigned to this heat yet.', style: TextStyle(color: TrueLapColors.textMuted))
                else
                  ...h.lanes.map((l) => ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 14,
                          child: Text('${l.laneNumber}', style: const TextStyle(fontSize: 12)),
                        ),
                        title: Text('#${l.bibNumber} ${l.participantName}'),
                        subtitle: Text(l.teamName),
                      )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Next Scheduled Race + Registered Timing Devices
        if (nextRace != null)
          Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Race Programme Queue (${queue.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 6),
                ...queue.take(8).map((q) {
                  final isCurrent = q.heat.id == h.id;
                  return ListTile(
                    dense: true,
                    selected: isCurrent,
                    leading: CircleAvatar(
                      radius: 14,
                      child: Text(q.raceCode, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                    title: Text('${q.event.categoryName} ${q.event.discipline} — Heat ${q.heat.heatNumber}'),
                    subtitle: Text('${q.trackLabel} • ${q.queueStatus.label}', style: const TextStyle(fontSize: 11)),
                    onTap: () async {
                      await widget.controller.selectRaceSession(
                        tournamentId: widget.tournament.id,
                        eventId: q.event.id,
                        roundId: q.round.id,
                        heatId: q.heat.id,
                        forceSwitch: true,
                      );
                      if (mounted) setState(() {});
                    },
                  );
                }),
              ],
            ),
          ),
        ),
        if (restConflicts.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Athlete Schedule / Rest Warnings',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: TrueLapColors.amberWarning),
                  ),
                  const SizedBox(height: 6),
                  ...restConflicts.take(5).map((c) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.warning_amber_rounded, color: TrueLapColors.amberWarning, size: 18),
                        title: Text('${c.participantName}: ${c.gapMinutes}m gap'),
                        subtitle: Text('${c.firstEventLabel} → ${c.secondEventLabel}', style: const TextStyle(fontSize: 11)),
                      )),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (nextRace != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.skip_next_rounded, color: TrueLapColors.cyanAccent),
              title: Text(
                'Next: ${nextRace.event.categoryName} ${nextRace.event.discipline} — Heat ${nextRace.heat.heatNumber}',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              trailing: TextButton(
                key: const Key('btn_proceed_next_race'),
                onPressed: () async {
                  await widget.controller.selectRaceSession(
                    tournamentId: widget.tournament.id,
                    eventId: nextRace.event.id,
                    roundId: nextRace.round.id,
                    heatId: nextRace.heat.id,
                    forceSwitch: true,
                  );
                  if (mounted) setState(() {});
                },
                child: const Text('Proceed to Next Race'),
              ),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Race Programme Queue (${queue.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 6),
                ...queue.take(8).map((q) {
                  final isCurrent = q.heat.id == h.id;
                  return ListTile(
                    dense: true,
                    selected: isCurrent,
                    leading: CircleAvatar(
                      radius: 14,
                      child: Text(q.raceCode, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                    ),
                    title: Text('${q.event.categoryName} ${q.event.discipline} — Heat ${q.heat.heatNumber}'),
                    subtitle: Text('${q.trackLabel} • ${q.queueStatus.label}', style: const TextStyle(fontSize: 11)),
                    onTap: () async {
                      await widget.controller.selectRaceSession(
                        tournamentId: widget.tournament.id,
                        eventId: q.event.id,
                        roundId: q.round.id,
                        heatId: q.heat.id,
                        forceSwitch: true,
                      );
                      if (mounted) setState(() {});
                    },
                  );
                }),
              ],
            ),
          ),
        ),
        if (restConflicts.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Athlete Schedule / Rest Warnings',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: TrueLapColors.amberWarning),
                  ),
                  const SizedBox(height: 6),
                  ...restConflicts.take(5).map((c) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.warning_amber_rounded, color: TrueLapColors.amberWarning, size: 18),
                        title: Text('${c.participantName}: ${c.gapMinutes}m gap'),
                        subtitle: Text('${c.firstEventLabel} → ${c.secondEventLabel}', style: const TextStyle(fontSize: 11)),
                      )),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Registered Timing Devices (${widget.registeredDevices.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 6),
                if (widget.registeredDevices.isEmpty)
                  const Text(
                    'No trackside devices registered yet. Open Device Hub to pair Starter & Finish Camera.',
                    style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                  )
                else
                  ...widget.registeredDevices.map((d) => ListTile(
                        dense: true,
                        leading: Icon(
                          d.status == DeviceRegistrationStatus.active ? Icons.check_circle : Icons.device_unknown,
                          color: d.status == DeviceRegistrationStatus.active
                              ? TrueLapColors.emeraldVerified
                              : TrueLapColors.amberWarning,
                          size: 18,
                        ),
                        title: Text(d.deviceName, style: const TextStyle(fontSize: 13)),
                        subtitle: Text('${d.role.name} • ${d.operatorName ?? 'Unassigned'}', style: const TextStyle(fontSize: 11)),
                      )),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
