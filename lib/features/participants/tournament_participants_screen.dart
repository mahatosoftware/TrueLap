import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/age_eligibility_service.dart';
import 'package:truelap/core/services/participant_import_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Tournament-level Central Participant Registry with DOB-derived age,
/// duplicate detection, manual add/edit, and validated bulk CSV/TSV import.
class TournamentParticipantsScreen extends StatefulWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final bool canEdit;

  const TournamentParticipantsScreen({
    super.key,
    required this.controller,
    required this.tournament,
    this.canEdit = true,
  });

  @override
  State<TournamentParticipantsScreen> createState() =>
      _TournamentParticipantsScreenState();
}

class _TournamentParticipantsScreenState
    extends State<TournamentParticipantsScreen> {
  String _searchQuery = '';
  String _genderFilter = 'ALL';
  String _teamFilter = 'ALL';

  Tournament get _tournament =>
      widget.controller.tournaments
          .where((t) => t.id == widget.tournament.id)
          .firstOrNull ??
      widget.tournament;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final t = _tournament;
        final participants = t.participants;
        final teams = {
          'ALL',
          ...participants
              .map((p) => p.teamName)
              .where((name) => name.trim().isNotEmpty),
        }.toList()
          ..sort();

        final filtered = participants.where((p) {
          final q = _searchQuery.trim().toLowerCase();
          final matchesQ = q.isEmpty ||
              p.name.toLowerCase().contains(q) ||
              p.bibNumber.toLowerCase().contains(q) ||
              p.athleteId.toLowerCase().contains(q) ||
              p.teamName.toLowerCase().contains(q);
          final matchesGender = _genderFilter == 'ALL' ||
              AgeEligibilityService.normalizeGender(p.gender).toLowerCase() ==
                  _genderFilter.toLowerCase();
          final matchesTeam = _teamFilter == 'ALL' || p.teamName == _teamFilter;
          return matchesQ && matchesGender && matchesTeam;
        }).toList();

        return Column(
          children: [
            _buildToolbar(context, t, teams),
            Expanded(
              child: filtered.isEmpty
                  ? _buildEmptyState(context, t)
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = filtered[index];
                        final age = AgeEligibilityService.calculateAgeYears(
                          p.dob,
                          t.effectiveAgeReferenceDate,
                        );
                        final regCount = t.eventRegistrations
                            .where((r) => r.participantId == p.id)
                            .length;
                        return Card(
                          margin: EdgeInsets.zero,
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: TrueLapColors.electricBlue
                                  .withValues(alpha: 0.14),
                              child: Text(
                                p.bibNumber.isNotEmpty ? p.bibNumber : '?',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: TrueLapColors.electricBlue,
                                ),
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    p.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                                if (regCount > 0)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text('$regCount ev',
                                        style: const TextStyle(fontSize: 11)),
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              [
                                if (p.athleteId.isNotEmpty) 'ID: ${p.athleteId}',
                                p.teamName,
                                AgeEligibilityService.normalizeGender(p.gender)
                                        .isNotEmpty
                                    ? AgeEligibilityService.normalizeGender(
                                        p.gender)
                                    : p.gender,
                                age != null ? 'Age $age' : 'DOB: ${p.dob.isEmpty ? "N/A" : p.dob}',
                                if (p.seedTimeSeconds != null)
                                  'Seed ${p.seedTimeSeconds!.toStringAsFixed(2)}s',
                              ].join(' • '),
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: widget.canEdit
                                ? IconButton(
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    tooltip: 'Edit Athlete',
                                    onPressed: () =>
                                        _showParticipantFormDialog(context, t, existing: p),
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildToolbar(BuildContext context, Tournament t, List<String> teams) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search name, Athlete ID, Bib #, or team...',
                    prefixIcon: Icon(Icons.search, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v),
                ),
              ),
              if (widget.canEdit) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.upload_file, size: 18),
                  label: const Text('Bulk Import'),
                  onPressed: () => _showBulkImportDialog(context, t),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  icon: const Icon(Icons.person_add, size: 18),
                  label: const Text('Add'),
                  onPressed: () => _showParticipantFormDialog(context, t),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(
                  '${t.participants.length} athletes • Age ref: ${t.effectiveAgeReferenceDate.toIso8601String().split('T').first}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(width: 12),
                for (final g in const ['ALL', 'Male', 'Female', 'Other'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(g),
                      selected: _genderFilter == g,
                      onSelected: (_) => setState(() => _genderFilter = g),
                    ),
                  ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: teams.contains(_teamFilter) ? _teamFilter : 'ALL',
                  isDense: true,
                  items: teams
                      .map((tm) => DropdownMenuItem(
                            value: tm,
                            child: Text(tm == 'ALL' ? 'All Teams' : tm),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _teamFilter = v ?? 'ALL'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, Tournament t) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.groups_outlined, size: 56, color: TrueLapColors.textMuted),
            const SizedBox(height: 12),
            Text(
              t.participants.isEmpty
                  ? 'No participants registered yet.'
                  : 'No participants match the current filter.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (widget.canEdit && t.participants.isEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.person_add),
                    label: const Text('Add Athlete'),
                    onPressed: () => _showParticipantFormDialog(context, t),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Import CSV / Excel'),
                    onPressed: () => _showBulkImportDialog(context, t),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showParticipantFormDialog(
    BuildContext context,
    Tournament t, {
    Participant? existing,
  }) async {
    final isEdit = existing != null;
    final athleteIdCtrl = TextEditingController(text: existing?.athleteId ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final dobCtrl = TextEditingController(text: existing?.dob ?? '2011-01-01');
    final bibCtrl = TextEditingController(text: existing?.bibNumber ?? '');
    final teamCtrl = TextEditingController(text: existing?.teamName ?? '');
    final seedCtrl = TextEditingController(
      text: existing?.seedTimeSeconds?.toString() ?? '',
    );
    final phoneCtrl = TextEditingController(text: existing?.contactPhone ?? '');
    final emailCtrl = TextEditingController(text: existing?.contactEmail ?? '');
    String gender = existing != null
        ? (AgeEligibilityService.normalizeGender(existing.gender).isNotEmpty
            ? AgeEligibilityService.normalizeGender(existing.gender)
            : 'Male')
        : 'Male';
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final calcAge = AgeEligibilityService.calculateAgeYears(
            dobCtrl.text,
            t.effectiveAgeReferenceDate,
          );
          return AlertDialog(
            title: Text(isEdit ? 'Edit Athlete' : 'Register Athlete'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (errorMsg != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: TrueLapColors.falseStartRed.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          errorMsg!,
                          style: const TextStyle(
                            color: TrueLapColors.falseStartRed,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    TextField(
                      controller: athleteIdCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Unique Athlete ID *',
                        hintText: 'e.g. ATH001',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Full Name *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: dobCtrl,
                            decoration: InputDecoration(
                              labelText: 'Date of Birth (YYYY-MM-DD) *',
                              helperText: calcAge != null
                                  ? 'Age on meet date: $calcAge yrs'
                                  : 'Enter valid date',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setDialogState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        DropdownButton<String>(
                          value: gender,
                          items: const [
                            DropdownMenuItem(value: 'Male', child: Text('Male')),
                            DropdownMenuItem(value: 'Female', child: Text('Female')),
                            DropdownMenuItem(value: 'Other', child: Text('Other')),
                          ],
                          onChanged: (v) {
                            if (v != null) setDialogState(() => gender = v);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: teamCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Team / School / Club *',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: bibCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Bib # *',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: seedCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Seed Mark (s / m)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: phoneCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Phone (optional)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: emailCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Email (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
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
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  final dob = dobCtrl.text.trim();
                  final bib = bibCtrl.text.trim();
                  final team = teamCtrl.text.trim();
                  final athleteId = athleteIdCtrl.text.trim().isNotEmpty
                      ? athleteIdCtrl.text.trim()
                      : (existing?.athleteId ?? 'ATH_${t.id}_${bib.isNotEmpty ? bib : DateTime.now().millisecondsSinceEpoch}');
                  if (name.isEmpty || team.isEmpty || bib.isEmpty) {
                    setDialogState(() => errorMsg = 'Full name, team, and bib number are required.');
                    return;
                  }
                  if (AgeEligibilityService.calculateAgeYears(
                        dob,
                        t.effectiveAgeReferenceDate,
                      ) ==
                      null) {
                    setDialogState(() => errorMsg = 'Enter a valid Date of Birth (YYYY-MM-DD).');
                    return;
                  }

                  final candidate = Participant(
                    id: existing?.id ??
                        'p_${t.id}_${athleteId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')}',
                    eventId: t.id,
                    organizationId: t.orgId,
                    athleteId: athleteId,
                    name: name,
                    gender: gender,
                    dob: dob,
                    teamName: team,
                    bibNumber: bib,
                    seedTimeSeconds: double.tryParse(seedCtrl.text.trim()),
                    contactPhone: phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
                    contactEmail: emailCtrl.text.trim().isEmpty ? null : emailCtrl.text.trim(),
                    nominationSource: existing?.nominationSource ?? NominationSource.manual.name,
                    registrationStatus: existing?.registrationStatus ?? RegistrationStatus.active.name,
                  );

                  try {
                    await widget.controller.saveParticipant(
                      tournamentId: t.id,
                      participant: candidate,
                      isEdit: isEdit,
                    );
                    if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  } catch (e) {
                    setDialogState(() => errorMsg = e.toString());
                  }
                },
                child: Text(isEdit ? 'Save Changes' : 'Register'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showBulkImportDialog(BuildContext context, Tournament t) async {
    bool includeEvents = false;
    final inputCtrl = TextEditingController(
      text: ParticipantImportService.participantsTemplateCsv,
    );
    ParticipantImportPreview? preview;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Bulk Participant Import (CSV / TSV)'),
            content: SizedBox(
              width: 620,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceChip(
                          label: const Text('Participants Only'),
                          selected: !includeEvents,
                          onSelected: (_) => setDialogState(() {
                            includeEvents = false;
                            preview = null;
                            inputCtrl.text =
                                ParticipantImportService.participantsTemplateCsv;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('With Event Nominations'),
                          selected: includeEvents,
                          onSelected: (_) => setDialogState(() {
                            includeEvents = true;
                            preview = null;
                            inputCtrl.text = ParticipantImportService
                                .participantsWithEventsTemplateCsv;
                          }),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copy Template'),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(
                              text: includeEvents
                                  ? ParticipantImportService
                                      .participantsWithEventsTemplateCsv
                                  : ParticipantImportService
                                      .participantsTemplateCsv,
                            ));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('CSV template copied.')),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: inputCtrl,
                      maxLines: 7,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      decoration: const InputDecoration(
                        labelText: 'Paste CSV or Excel TSV rows (with header)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.preview, size: 18),
                          label: const Text('Validate & Preview'),
                          onPressed: () {
                            setDialogState(() {
                              preview = ParticipantImportService
                                  .buildParticipantPreview(
                                rawInput: inputCtrl.text,
                                tournament: t,
                                organizationId: t.orgId,
                                includeEventNominations: includeEvents,
                              );
                            });
                          },
                        ),
                        if (preview != null &&
                            (preview!.rejectedCount > 0 ||
                                preview!.warningCount > 0)) ...[
                          const SizedBox(width: 8),
                          TextButton.icon(
                            icon: const Icon(Icons.download, size: 16),
                            label: const Text('Copy Error Report'),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(
                                text: preview!.buildErrorReportCsv(),
                              ));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Error report CSV copied.')),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    if (preview != null) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Chip(
                            label: Text('Valid: ${preview!.validCount}'),
                            backgroundColor: TrueLapColors.emeraldVerified
                                .withValues(alpha: 0.16),
                          ),
                          Chip(
                            label: Text('Warnings: ${preview!.warningCount}'),
                            backgroundColor:
                                TrueLapColors.amberWarning.withValues(alpha: 0.16),
                          ),
                          Chip(
                            label: Text('Rejected: ${preview!.rejectedCount}'),
                            backgroundColor: TrueLapColors.falseStartRed
                                .withValues(alpha: 0.16),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 220),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: preview!.rows.length,
                          itemBuilder: (_, idx) {
                            final r = preview!.rows[idx];
                            final color = switch (r.status) {
                              ImportRowStatus.valid => TrueLapColors.emeraldVerified,
                              ImportRowStatus.warning => TrueLapColors.amberWarning,
                              ImportRowStatus.rejected => TrueLapColors.falseStartRed,
                            };
                            final msg = [...r.errors, ...r.warnings].join(' | ');
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                r.status == ImportRowStatus.rejected
                                    ? Icons.error_outline
                                    : (r.status == ImportRowStatus.warning
                                        ? Icons.warning_amber_rounded
                                        : Icons.check_circle_outline),
                                color: color,
                                size: 18,
                              ),
                              title: Text(
                                'Row ${r.rowNumber}: ${r.participant?.name ?? ''} (#${r.participant?.bibNumber ?? ''})${r.calculatedAge != null ? " • ${r.calculatedAge}y" : ""}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              subtitle: msg.isNotEmpty
                                  ? Text(msg, style: TextStyle(fontSize: 11, color: color))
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
                onPressed: preview == null || preview!.readyToImportCount == 0
                    ? null
                    : () async {
                        final messenger = ScaffoldMessenger.of(context);
                        int saved = 0;
                        int regAdded = 0;
                        for (final row in preview!.importableRows) {
                          final p = row.participant!;
                          await widget.controller.saveParticipant(
                            tournamentId: t.id,
                            participant: p,
                          );
                          saved++;
                          if (includeEvents && row.matchedEventIds.isNotEmpty) {
                            for (final evId in row.matchedEventIds) {
                              final res = await widget.controller
                                  .assignParticipantsToEvent(
                                tournamentId: t.id,
                                eventId: evId,
                                participants: [p],
                                source: NominationSource.csvImport,
                              );
                              regAdded += res.addedCount;
                            }
                          }
                        }
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Imported $saved athlete(s)${includeEvents ? " and $regAdded event nomination(s)" : ""}. Rejected: ${preview!.rejectedCount}.',
                            ),
                          ),
                        );
                      },
                child: Text(
                  preview == null
                      ? 'Confirm Import'
                      : 'Import ${preview!.readyToImportCount} Athlete(s)',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
