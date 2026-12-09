import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/organization/create_organization_dialog.dart';

/// 7-Step Simplified Tournament Setup Wizard.
/// Produces a complete [Tournament] with Categories, Events, Rounds, Heats,
/// Qualification Rules, and Participants, then returns it to open Race Control.
class TournamentSetupWizardScreen extends StatefulWidget {
  final String orgId;
  final List<Organization> availableOrganizations;
  final ValueChanged<Organization>? onOrganizationCreated;

  const TournamentSetupWizardScreen({
    super.key,
    this.orgId = '',
    this.availableOrganizations = const [],
    this.onOrganizationCreated,
  });

  @override
  State<TournamentSetupWizardScreen> createState() => _TournamentSetupWizardScreenState();
}

class _TournamentSetupWizardScreenState extends State<TournamentSetupWizardScreen> {
  int _step = 0;

  // Step 1: Tournament Details
  final String _tournamentId = Tournament.generateTournamentId();
  late String _selectedOrgId;
  late List<Organization> _organizations;
  final _nameCtrl = TextEditingController();
  final _venueCtrl = TextEditingController();
  final _pinCtrl = TextEditingController(text: Tournament.generateSessionPin());

  // Step 2: Track & Lane Count
  int _laneCount = 8;

  // Step 3: Categories
  final List<String> _categories = [];
  final _newCatCtrl = TextEditingController();

  // Step 4: Events per Category
  final List<Map<String, dynamic>> _eventSpecs = [];
  String? _selectedCatForNewEvent;
  final _newDiscCtrl = TextEditingController();
  final _newDistCtrl = TextEditingController();

  // Step 5: Participants
  final List<Participant> _participants = [];
  final _pNameCtrl = TextEditingController();
  final _pBibCtrl = TextEditingController();
  final _pTeamCtrl = TextEditingController();
  final _pSeedCtrl = TextEditingController();

  // Step 6: Format & Qualification Rules
  int _qualifiersPerHeat = 2;
  int _fastestAdditional = 2;
  SeedingMode _seedingMode = SeedingMode.serpentine;

  // Step 7: Generated Events Preview
  List<TournamentEvent> _previewEvents = [];

  @override
  void initState() {
    super.initState();
    _organizations = List<Organization>.from(widget.availableOrganizations);
    _selectedOrgId = widget.orgId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _venueCtrl.dispose();
    _pinCtrl.dispose();
    _newCatCtrl.dispose();
    _newDiscCtrl.dispose();
    _newDistCtrl.dispose();
    _pNameCtrl.dispose();
    _pBibCtrl.dispose();
    _pTeamCtrl.dispose();
    _pSeedCtrl.dispose();
    super.dispose();
  }

  Future<void> _showWizardCsvTemplateImportDialog() async {
    const templateHeader = 'Bib,Name,Team,Gender,Category,SeedTime';
    final csvCtrl = TextEditingController(text: '$templateHeader\n');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.description_outlined, color: TrueLapColors.cyanAccent),
            SizedBox(width: 8),
            Expanded(child: Text('Import Athletes (CSV Template)')),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'CSV Template Format:',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: TrueLapColors.cardBorder),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: SelectableText(
                          '$templateHeader\n101,Athlete Name,Team Name,M,Boys U16,11.50',
                          style: TextStyle(fontFamily: 'monospace', fontSize: 11),
                        ),
                      ),
                      IconButton(
                        key: const Key('btn_copy_wizard_csv_template'),
                        tooltip: 'Copy CSV Template',
                        icon: const Icon(Icons.copy, size: 16, color: TrueLapColors.cyanAccent),
                        onPressed: () {
                          Clipboard.setData(const ClipboardData(
                            text: '$templateHeader\n101,Athlete Name,Team Name,M,Boys U16,11.50',
                          ));
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('CSV template copied to clipboard.')),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('field_wizard_csv_import'),
                  controller: csvCtrl,
                  maxLines: 6,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: 'Paste CSV Rows Here',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton.icon(
            key: const Key('btn_wizard_confirm_csv_import'),
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.emeraldVerified,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.upload_file, size: 16),
            label: const Text('Import Athletes'),
            onPressed: () {
              final raw = csvCtrl.text.trim();
              if (raw.isEmpty) {
                Navigator.of(ctx).pop();
                return;
              }
              final rows = csv.decode(raw);
              final imported = <Participant>[];
              for (int i = 0; i < rows.length; i++) {
                final row = rows[i];
                if (row.length < 2) continue;
                final firstCol = row[0].toString().trim();
                if (i == 0 && firstCol.toLowerCase().contains('bib')) continue;
                final name = row[1].toString().trim();
                if (name.isEmpty) continue;
                final team = row.length > 2 ? row[2].toString().trim() : '';
                final gender = row.length > 3 ? row[3].toString().trim() : 'M';
                final cat = row.length > 4 && row[4].toString().trim().isNotEmpty
                    ? row[4].toString().trim()
                    : (_categories.isNotEmpty ? _categories.first : 'Open');
                final seed = row.length > 5 ? double.tryParse(row[5].toString().trim()) : null;
                if (!_categories.contains(cat)) {
                  _categories.add(cat);
                }
                imported.add(
                  Participant(
                    id: 'p_csv_${DateTime.now().millisecondsSinceEpoch}_$i',
                    eventId: '',
                    organizationId: _selectedOrgId,
                    name: name,
                    gender: gender.isEmpty ? 'M' : gender,
                    dob: '2010-01-01',
                    teamName: team,
                    bibNumber: firstCol,
                    category: cat,
                    status: AthleteStatus.checkedIn,
                    seedTimeSeconds: seed,
                  ),
                );
              }
              if (imported.isNotEmpty) {
                setState(() => _participants.addAll(imported));
              }
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  Tournament _buildTournament() {
    final trnId = _tournamentId;
    final cats = <EventCategory>[];
    final catIdMap = <String, String>{};
    for (int i = 0; i < _categories.length; i++) {
      final cName = _categories[i];
      final cId = '${trnId}_cat_$i';
      catIdMap[cName] = cId;
      cats.add(EventCategory(id: cId, eventId: trnId, name: cName));
    }

    final rule = QualificationRule(
      type: QualificationType.topNPlusFastestRemaining,
      qualifiersPerHeat: _qualifiersPerHeat,
      fastestAdditionalCount: _fastestAdditional,
      totalTargetFinalists: _laneCount,
    );

    final events = <TournamentEvent>[];
    for (int i = 0; i < _eventSpecs.length; i++) {
      final spec = _eventSpecs[i];
      final catName = spec['category'] as String;
      final disc = spec['discipline'] as String;
      final dist = spec['distance'] as int;
      final evId = '${trnId}_ev_$i';
      final rId = '${evId}_r1';

      final catParticipants = _participants.where((p) => p.category == catName).toList();
      final rawHeats = HeatGenerator.generateHeats(
        raceId: evId,
        participants: catParticipants,
        laneCount: _laneCount,
        mode: _seedingMode,
      );
      final roundType = rawHeats.length <= 1 ? RoundType.finalRound : RoundType.preliminary;
      final heats = rawHeats
          .map((h) => h.copyWith(roundId: rId, roundType: roundType, totalHeats: rawHeats.length))
          .toList();

      events.add(
        TournamentEvent(
          id: evId,
          tournamentId: trnId,
          categoryId: catIdMap[catName] ?? 'cat_default',
          categoryName: catName,
          discipline: disc,
          distanceMeters: dist,
          qualificationRule: rule,
          seedingMode: _seedingMode,
          scheduledTime: DateTime.now().add(Duration(minutes: i * 15)),
          rounds: [
            TournamentRound(
              id: rId,
              eventId: evId,
              roundType: roundType,
              roundNumber: 1,
              heats: heats,
              qualificationRule: rule,
            ),
          ],
        ),
      );
    }

    return Tournament(
      id: trnId,
      orgId: _selectedOrgId,
      name: _nameCtrl.text.trim().isEmpty ? 'Untitled Tournament' : _nameCtrl.text.trim(),
      venue: _venueCtrl.text.trim().isEmpty ? 'Main Track' : _venueCtrl.text.trim(),
      laneCount: _laneCount,
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 2)),
      sessionPin: _pinCtrl.text.trim().isEmpty
          ? Tournament.generateSessionPin()
          : _pinCtrl.text.trim(),
      categories: cats,
      events: events,
      participants: _participants.map((p) => Participant(
        id: p.id,
        eventId: trnId,
        organizationId: _selectedOrgId,
        name: p.name,
        gender: p.gender,
        dob: p.dob,
        teamName: p.teamName,
        bibNumber: p.bibNumber,
        category: p.category,
        status: p.status,
        seedTimeSeconds: p.seedTimeSeconds,
      )).toList(),
    );
  }

  void _generatePreview() {
    final t = _buildTournament();
    setState(() {
      _previewEvents = t.events;
    });
  }

  @override
  Widget build(BuildContext context) {
    final stepTitles = [
      '1. Details',
      '2. Track',
      '3. Categories',
      '4. Events',
      '5. Athletes',
      '6. Format',
      '7. Heats',
    ];

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceBg = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    final scaffoldBg = isDark ? TrueLapColors.darkBackground : theme.scaffoldBackgroundColor;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: const Text('Tournament Setup Wizard', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: surfaceBg,
      ),
      body: SafeArea(
        top: false,
        child: Column(
        children: [
          Container(
            color: surfaceBg,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(stepTitles.length, (i) {
                  final active = i == _step;
                  final done = i < _step;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        stepTitles[i],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: active ? FontWeight.bold : FontWeight.normal,
                          color: active ? Colors.black : (done ? TrueLapColors.emeraldVerified : theme.colorScheme.onSurface),
                        ),
                      ),
                      selected: active,
                      selectedColor: TrueLapColors.cyanAccent,
                      backgroundColor: scaffoldBg,
                      onSelected: (_) {
                        if (i == 6) _generatePreview();
                        setState(() => _step = i);
                      },
                    ),
                  );
                }),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _buildStepBody(),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: surfaceBg,
              border: Border(top: BorderSide(color: isDark ? TrueLapColors.cardBorder : theme.dividerColor)),
            ),
            child: Row(
              children: [
                if (_step > 0) ...[
                  OutlinedButton(
                    onPressed: () => setState(() => _step--),
                    child: const Text('Back'),
                  ),
                  const SizedBox(width: 8),
                ],
                const Spacer(),
                if (_step < 6)
                  ElevatedButton.icon(
                    key: const Key('btn_wizard_next'),
                    style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text('Next'),
                    onPressed: () {
                      if (_step == 2 && _categories.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please add at least one category before proceeding.')),
                        );
                        return;
                      }
                      if (_step == 3 && _eventSpecs.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please add at least one event before proceeding.')),
                        );
                        return;
                      }
                      if (_step == 5) _generatePreview();
                      setState(() => _step++);
                    },
                  )
                else
                  Flexible(
                    flex: 3,
                    child: ElevatedButton.icon(
                      key: const Key('btn_wizard_launch_race_control'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: TrueLapColors.emeraldVerified,
                        foregroundColor: Colors.black,
                      ),
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: const Text(
                        'Create & Open Race Control',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        final created = _buildTournament();
                        Navigator.of(context).pop(created);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildStepBody() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final onSurface = theme.colorScheme.onSurface;
    final surfaceBg = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('wizard_tournament_name'),
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Tournament Name',
                hintText: 'e.g. Annual Athletics Meet',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('wizard_tournament_venue'),
              controller: _venueCtrl,
              decoration: const InputDecoration(
                labelText: 'Venue / Track',
                hintText: 'e.g. Main Synthetic Track A',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('wizard_tournament_pin'),
              controller: _pinCtrl,
              decoration: const InputDecoration(labelText: 'Session PIN (6-digit)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('wizard_org_dropdown_${_organizations.length}_$_selectedOrgId'),
                    isExpanded: true,
                    initialValue: _organizations.any((o) => o.id == _selectedOrgId) ? _selectedOrgId : '',
                    decoration: const InputDecoration(
                      labelText: 'Organization (Optional)',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('None / Independent Event'),
                      ),
                      ..._organizations.map((org) => DropdownMenuItem<String>(
                            value: org.id,
                            child: Text('${org.name} (${org.type})', overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: (val) => setState(() => _selectedOrgId = val ?? ''),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 56,
                  child: OutlinedButton.icon(
                    key: const Key('btn_wizard_create_org'),
                    icon: const Icon(Icons.add_business_outlined, size: 18),
                    label: const Text('New Org'),
                    onPressed: () async {
                      final org = await showCreateOrganizationDialog(context);
                      if (org != null && mounted) {
                        setState(() {
                          _organizations.add(org);
                          _selectedOrgId = org.id;
                        });
                        widget.onOrganizationCreated?.call(org);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Track Lane Configuration', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              children: [4, 6, 8, 10].map((count) {
                return ChoiceChip(
                  label: Text('$count Lanes'),
                  selected: _laneCount == count,
                  onSelected: (_) => setState(() => _laneCount = count),
                );
              }).toList(),
            ),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Age / Competition Categories', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newCatCtrl,
                    decoration: const InputDecoration(labelText: 'New Category (e.g. Open Men)', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final val = _newCatCtrl.text.trim();
                    if (val.isNotEmpty && !_categories.contains(val)) {
                      setState(() {
                        _categories.add(val);
                        _selectedCatForNewEvent = val;
                        _newCatCtrl.clear();
                      });
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_categories.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No categories added yet. Enter a category name (e.g. "Senior Men", "Girls U-16") and tap Add.',
                  style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((c) {
                  return Chip(
                    label: Text(c),
                    onDeleted: () => setState(() {
                      _categories.remove(c);
                      _eventSpecs.removeWhere((e) => e['category'] == c);
                      if (_categories.isNotEmpty && !_categories.contains(_selectedCatForNewEvent)) {
                        _selectedCatForNewEvent = _categories.first;
                      } else if (_categories.isEmpty) {
                        _selectedCatForNewEvent = null;
                      }
                    }),
                  );
                }).toList(),
              ),
          ],
        );
      case 3:
        if (_categories.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Events Under Each Category', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 24),
              const Center(
                child: Text(
                  'Please add at least one category in Step 3 before configuring events.',
                  style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                ),
              ),
            ],
          );
        }
        final activeCategory = _categories.contains(_selectedCatForNewEvent) ? _selectedCatForNewEvent! : _categories.first;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Events Under Each Category', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: activeCategory,
              decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
              items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedCatForNewEvent = v);
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _newDiscCtrl,
                    decoration: const InputDecoration(labelText: 'Event (e.g. 100m Sprint)', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _newDistCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Meters', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final disc = _newDiscCtrl.text.trim();
                    final dist = int.tryParse(_newDistCtrl.text.trim()) ?? 100;
                    if (disc.isNotEmpty) {
                      setState(() {
                        _eventSpecs.add({
                          'category': activeCategory,
                          'discipline': disc,
                          'distance': dist,
                        });
                        _newDiscCtrl.clear();
                        _newDistCtrl.clear();
                      });
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_eventSpecs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'No events configured yet. Select a category, enter event discipline & distance, and tap Add.',
                    style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                  ),
                ),
              )
            else
              ..._eventSpecs.asMap().entries.map((entry) {
                final idx = entry.key;
                final spec = entry.value;
                return ListTile(
                  dense: true,
                  title: Text('${spec['category']} — ${spec['discipline']}', style: TextStyle(color: onSurface)),
                  subtitle: Text('${spec['distance']}m', style: const TextStyle(color: TrueLapColors.textMuted)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: TrueLapColors.falseStartRed, size: 18),
                    onPressed: () => setState(() => _eventSpecs.removeAt(idx)),
                  ),
                );
              }),
          ],
        );
      case 4:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Participants (${_participants.length})',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                TextButton.icon(
                  key: const Key('btn_wizard_import_csv_template'),
                  icon: const Icon(Icons.upload_file, size: 16),
                  label: const Text('CSV Template / Import'),
                  onPressed: _showWizardCsvTemplateImportDialog,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _pNameCtrl,
                    decoration: const InputDecoration(labelText: 'Athlete Name', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pBibCtrl,
                    decoration: const InputDecoration(labelText: 'Bib', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final n = _pNameCtrl.text.trim();
                    final b = _pBibCtrl.text.trim();
                    if (n.isNotEmpty && b.isNotEmpty) {
                      setState(() {
                        _participants.add(
                          Participant(
                            id: 'p_${DateTime.now().millisecondsSinceEpoch}',
                            eventId: '',
                            organizationId: widget.orgId,
                            name: n,
                            gender: 'Open',
                            dob: '2010-01-01',
                            teamName: _pTeamCtrl.text.trim().isEmpty ? 'Independent' : _pTeamCtrl.text.trim(),
                            bibNumber: b,
                            category: _categories.first,
                            status: AthleteStatus.checkedIn,
                            seedTimeSeconds: double.tryParse(_pSeedCtrl.text.trim()),
                          ),
                        );
                        _pNameCtrl.clear();
                        _pBibCtrl.clear();
                      });
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ..._participants.take(12).map((p) => ListTile(
                  dense: true,
                  leading: CircleAvatar(radius: 14, child: Text(p.bibNumber, style: const TextStyle(fontSize: 10))),
                  title: Text(p.name, style: TextStyle(color: onSurface, fontSize: 13)),
                  subtitle: Text('${p.category ?? ''} • ${p.teamName}', style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11)),
                )),
          ],
        );
      case 5:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Qualification & Seeding Rules', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text('Direct Qualifiers per Heat (Q)', style: TextStyle(color: Colors.white))),
                DropdownButton<int>(
                  value: _qualifiersPerHeat,
                  items: [1, 2, 3, 4].map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _qualifiersPerHeat = v);
                  },
                ),
              ],
            ),
            Row(
              children: [
                const Expanded(child: Text('Fastest Time Qualifiers (q)', style: TextStyle(color: Colors.white))),
                DropdownButton<int>(
                  value: _fastestAdditional,
                  items: [0, 1, 2, 3, 4].map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _fastestAdditional = v);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<SeedingMode>(
              segments: const [
                ButtonSegment(value: SeedingMode.serpentine, label: Text('Serpentine Seeding')),
                ButtonSegment(value: SeedingMode.randomWithTeamSeparation, label: Text('Team Separated')),
              ],
              selected: {_seedingMode},
              onSelectionChanged: (s) => setState(() => _seedingMode = s.first),
            ),
          ],
        );
      case 6:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Generated Heats & Schedule Preview', style: TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            if (_previewEvents.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'No events configured. Please go back to Step 4 and add at least one event.',
                    style: TextStyle(color: TrueLapColors.amberWarning),
                  ),
                ),
              )
            else
              ..._previewEvents.map((ev) {
                final heats = ev.rounds.isNotEmpty ? ev.rounds.first.heats : const <Heat>[];
                return Card(
                  color: surfaceBg,
                  child: ListTile(
                    title: Text('${ev.categoryName} — ${ev.discipline}', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${heats.length} Heat(s) • ${heats.fold<int>(0, (sum, h) => sum + h.lanes.length)} Athletes',
                      style: const TextStyle(color: TrueLapColors.textMuted),
                    ),
                  ),
                );
              }),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
