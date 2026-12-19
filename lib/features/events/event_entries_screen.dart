import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/age_eligibility_service.dart';
import 'package:truelap/core/services/participant_import_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';

/// Participant-to-Event Assignment (Manual + Bulk Nomination) and Automatic Heat Generation screen.
class EventEntriesScreen extends StatefulWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final bool canEdit;

  const EventEntriesScreen({
    super.key,
    required this.controller,
    required this.tournament,
    this.canEdit = true,
  });

  @override
  State<EventEntriesScreen> createState() => _EventEntriesScreenState();
}

class _EventEntriesScreenState extends State<EventEntriesScreen> {
  String? _selectedEventId;
  SeedingMode _seedingMode = SeedingMode.serpentine;

  Tournament get _tournament =>
      widget.controller.tournaments
          .where((t) => t.id == widget.tournament.id)
          .firstOrNull ??
      widget.tournament;

  TournamentEvent? _selectedEvent(Tournament t) {
    if (t.events.isEmpty) return null;
    if (_selectedEventId != null) {
      final found = t.events.where((e) => e.id == _selectedEventId).firstOrNull;
      if (found != null) return found;
    }
    return t.events.first;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final t = _tournament;
        final ev = _selectedEvent(t);
        if (ev == null) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No events configured yet. Create events in Tournament Setup first.'),
            ),
          );
        }

        final regs = t.eventRegistrations
            .where((r) => r.eventId == ev.id && r.status == RegistrationStatus.active)
            .toList();
        final plan = HeatGenerator.planHeats(
          participantCount: regs.length,
          laneCount: t.trackConfig.laneCount,
          maxAthletesPerHeat: ev.maxAthletesPerHeat ?? t.trackConfig.maxAthletesPerHeat,
          laneBased: ev.laneBased,
        );
        final hasLockedHeat = ev.rounds.any((r) => r.heats.any((h) => h.isLocked));

        return Column(
          children: [
            _buildEventHeader(context, t, ev, regs.length, plan, hasLockedHeat),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  // Registered Participants Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Registered Athletes (${regs.length})',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ),
                              if (widget.canEdit) ...[
                                TextButton.icon(
                                  icon: const Icon(Icons.upload_file, size: 16),
                                  label: const Text('Bulk Nominate'),
                                  onPressed: () => _showBulkNominationDialog(context, t),
                                ),
                                FilledButton.icon(
                                  icon: const Icon(Icons.person_add_alt_1, size: 16),
                                  label: const Text('Assign'),
                                  onPressed: () => _showManualAssignDialog(context, t, ev),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (regs.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No athletes assigned to this event yet. Use "Assign" or "Bulk Nominate" to register participants.',
                                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                              ),
                            )
                          else
                            ...regs.map((r) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    radius: 15,
                                    child: Text(r.bibNumber, style: const TextStyle(fontSize: 11)),
                                  ),
                                  title: Text(r.participantName,
                                      style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                    '${r.teamName} • ${r.gender}${r.seedMark != null ? " • Seed ${r.seedMark!.toStringAsFixed(2)}" : ""}${r.eligibilityWarnings.isNotEmpty ? " • ⚠ ${r.eligibilityWarnings.first}" : ""}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  trailing: widget.canEdit
                                      ? IconButton(
                                          icon: const Icon(Icons.remove_circle_outline, size: 18),
                                          tooltip: 'Remove entry',
                                          onPressed: () => widget.controller
                                              .removeEventRegistration(
                                            tournamentId: t.id,
                                            registrationId: r.id,
                                          ),
                                        )
                                      : null,
                                )),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Generated Rounds & Heats Preview
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Rounds & Heat Plan',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                              ),
                              if (widget.canEdit && ev.rounds.isNotEmpty)
                                TextButton.icon(
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Add Heat'),
                                  onPressed: () => widget.controller.addManualHeatToRound(
                                    tournamentId: t.id,
                                    eventId: ev.id,
                                    roundId: ev.rounds.first.id,
                                  ),
                                ),
                            ],
                          ),
                          if (ev.rounds.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No heats generated yet.',
                                style: TextStyle(color: TrueLapColors.textMuted),
                              ),
                            )
                          else
                            ...ev.rounds.map((rd) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 6),
                                      child: Text(
                                        '${rd.displayName} (${rd.heats.length} heat${rd.heats.length == 1 ? "" : "s"})',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: TrueLapColors.electricBlue,
                                        ),
                                      ),
                                    ),
                                    ...rd.heats.map((h) => Container(
                                          margin: const EdgeInsets.only(bottom: 8),
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: h.isLocked
                                                  ? TrueLapColors.amberWarning
                                                  : Theme.of(context).dividerColor,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    'Heat ${h.heatNumber} (${h.lanes.length} athletes)',
                                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                                  ),
                                                  const Spacer(),
                                                  if (h.isLocked)
                                                    const Chip(
                                                      visualDensity: VisualDensity.compact,
                                                      avatar: Icon(Icons.lock, size: 14),
                                                      label: Text('LOCKED', style: TextStyle(fontSize: 10)),
                                                    ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: h.lanes
                                                    .map((l) => Chip(
                                                          visualDensity: VisualDensity.compact,
                                                          label: Text(
                                                            'L${l.laneNumber}: #${l.bibNumber} ${l.participantName}',
                                                            style: const TextStyle(fontSize: 11),
                                                          ),
                                                        ))
                                                    .toList(),
                                              ),
                                            ],
                                          ),
                                        )),
                                  ],
                                )),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEventHeader(
    BuildContext context,
    Tournament t,
    TournamentEvent ev,
    int regCount,
    ({bool requiresHeats, int heatsCount, RoundType initialRoundType}) plan,
    bool hasLockedHeat,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: ev.id,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Select Event',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: t.events
                      .map((e) => DropdownMenuItem(
                            value: e.id,
                            child: Text('${e.categoryName} — ${e.discipline}'),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedEventId = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  plan.requiresHeats
                      ? 'Plan: ${plan.heatsCount} Preliminary Heats'
                      : (regCount > 0 ? 'Plan: Direct Final' : 'Awaiting Entries'),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              DropdownButton<SeedingMode>(
                value: _seedingMode,
                isDense: true,
                items: const [
                  DropdownMenuItem(
                      value: SeedingMode.serpentine, child: Text('Performance (Serpentine)')),
                  DropdownMenuItem(
                      value: SeedingMode.randomWithTeamSeparation, child: Text('Team Separation')),
                  DropdownMenuItem(value: SeedingMode.randomDraw, child: Text('Random Draw')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _seedingMode = v);
                },
              ),
              if (widget.canEdit)
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.auto_fix_high, size: 16),
                  label: Text(hasLockedHeat ? 'Heats Locked' : 'Generate Heats'),
                  onPressed: hasLockedHeat
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            final heats = await widget.controller.generateHeatsForEvent(
                              tournamentId: t.id,
                              eventId: ev.id,
                              seedingModeOverride: _seedingMode,
                            );
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Generated ${heats.length} heat(s) for ${ev.categoryName} ${ev.discipline}.',
                                ),
                              ),
                            );
                          } catch (e) {
                            messenger.showSnackBar(SnackBar(content: Text('$e')));
                          }
                        },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showManualAssignDialog(
    BuildContext context,
    Tournament t,
    TournamentEvent ev,
  ) async {
    String query = '';
    final selectedIds = <String>{};
    final alreadyRegistered = t.eventRegistrations
        .where((r) => r.eventId == ev.id)
        .map((r) => r.participantId)
        .toSet();

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final filtered = t.participants.where((p) {
            if (alreadyRegistered.contains(p.id)) return false;
            final q = query.trim().toLowerCase();
            return q.isEmpty ||
                p.name.toLowerCase().contains(q) ||
                p.teamName.toLowerCase().contains(q) ||
                p.bibNumber.toLowerCase().contains(q);
          }).toList();

          return AlertDialog(
            title: Text('Assign to ${ev.categoryName} ${ev.discipline}'),
            content: SizedBox(
              width: 520,
              height: 420,
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Filter by name, bib, or team...',
                      prefixIcon: Icon(Icons.search, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setDialogState(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('No unassigned athletes match.'))
                        : ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (_, idx) {
                              final p = filtered[idx];
                              final elig = AgeEligibilityService
                                  .validateParticipantForEvent(
                                participant: p,
                                event: ev,
                                ageReferenceDate: t.effectiveAgeReferenceDate,
                                ageCategories: t.effectiveAgeCategories,
                              );
                              final checked = selectedIds.contains(p.id);
                              final statusMsg = [
                                ...elig.errors,
                                ...elig.warnings,
                              ].join(' ');
                              return CheckboxListTile(
                                dense: true,
                                value: checked,
                                onChanged: elig.isEligible
                                    ? (val) => setDialogState(() {
                                          if (val == true) {
                                            selectedIds.add(p.id);
                                          } else {
                                            selectedIds.remove(p.id);
                                          }
                                        })
                                    : null,
                                title: Text(
                                  '#${p.bibNumber} ${p.name} (${p.teamName})',
                                  style: const TextStyle(fontSize: 13),
                                ),
                                subtitle: Text(
                                  '${p.gender}${elig.calculatedAge != null ? " • Age ${elig.calculatedAge}" : ""}${statusMsg.isNotEmpty ? " • $statusMsg" : ""}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: !elig.isEligible
                                        ? TrueLapColors.falseStartRed
                                        : (elig.warnings.isNotEmpty
                                            ? TrueLapColors.amberWarning
                                            : null),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: selectedIds.isEmpty
                    ? null
                    : () async {
                        final toAdd = t.participants
                            .where((p) => selectedIds.contains(p.id))
                            .toList();
                        final res = await widget.controller
                            .assignParticipantsToEvent(
                          tournamentId: t.id,
                          eventId: ev.id,
                          participants: toAdd,
                          source: NominationSource.manual,
                        );
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Assigned ${res.addedCount} athlete(s). Skipped duplicates: ${res.skippedDuplicates}.',
                              ),
                            ),
                          );
                        }
                      },
                child: Text('Assign ${selectedIds.length} Selected'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showBulkNominationDialog(BuildContext context, Tournament t) async {
    final inputCtrl = TextEditingController(
      text: ParticipantImportService.eventNominationsTemplateCsv,
    );
    BulkNominationPreview? preview;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Bulk Event Nominations'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Matches strictly by AthleteID or Bib (never similar name).',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('Template'),
                        onPressed: () {
                          Clipboard.setData(const ClipboardData(
                            text: ParticipantImportService.eventNominationsTemplateCsv,
                          ));
                        },
                      ),
                    ],
                  ),
                  TextField(
                    controller: inputCtrl,
                    maxLines: 6,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.preview, size: 18),
                    label: const Text('Preview Matches'),
                    onPressed: () {
                      setDialogState(() {
                        preview = ParticipantImportService.buildBulkNominationPreview(
                          rawInput: inputCtrl.text,
                          tournament: t,
                        );
                      });
                    },
                  ),
                  if (preview != null) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        Chip(label: Text('Valid: ${preview!.validCount}')),
                        Chip(label: Text('Warnings: ${preview!.warningCount}')),
                        Chip(label: Text('Rejected: ${preview!.rejectedCount}')),
                      ],
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 200),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: preview!.rows.length,
                        itemBuilder: (_, idx) {
                          final r = preview!.rows[idx];
                          final issues = [...r.errors, ...r.warnings].join(' | ');
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              r.status == ImportRowStatus.rejected
                                  ? Icons.error_outline
                                  : Icons.check_circle_outline,
                              color: r.status == ImportRowStatus.rejected
                                  ? TrueLapColors.falseStartRed
                                  : TrueLapColors.emeraldVerified,
                              size: 18,
                            ),
                            title: Text(
                              'Row ${r.rowNumber}: ${r.athleteIdentifier} → ${r.eventName}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            subtitle: issues.isNotEmpty
                                ? Text(issues, style: const TextStyle(fontSize: 11))
                                : null,
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: preview == null || preview!.importableRows.isEmpty
                  ? null
                  : () async {
                      int totalAdded = 0;
                      for (final r in preview!.importableRows) {
                        final res = await widget.controller.assignParticipantsToEvent(
                          tournamentId: t.id,
                          eventId: r.matchedEvent!.id,
                          participants: [r.matchedParticipant!],
                          source: NominationSource.csvImport,
                        );
                        totalAdded += res.addedCount;
                      }
                      if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Confirmed $totalAdded event nomination(s).'),
                          ),
                        );
                      }
                    },
              child: const Text('Confirm Assignments'),
            ),
          ],
        ),
      ),
    );
  }
}
