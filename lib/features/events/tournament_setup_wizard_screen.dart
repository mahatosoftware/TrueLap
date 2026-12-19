import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:truelap/core/constants/athletics_catalogue.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/age_eligibility_service.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/participant_import_service.dart';
import 'package:truelap/core/services/tournament_edit_guard.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/organization/create_organization_dialog.dart';

enum TournamentWizardMode { create, edit }

/// 7-Step Tournament Setup Wizard supporting both **Create** and **Edit Existing** modes.
/// In Edit Mode, preserves the existing tournament ID, locked heats, started/completed
/// races, approved results, event registrations, and schedule records.
class TournamentSetupWizardScreen extends StatefulWidget {
  final String orgId;
  final List<Organization> availableOrganizations;
  final ValueChanged<Organization>? onOrganizationCreated;
  final TournamentWizardMode mode;
  final Tournament? initialTournament;
  final String? existingTournamentId;
  final FirestoreService? firestoreService;
  final bool canEdit;

  const TournamentSetupWizardScreen({
    super.key,
    this.orgId = '',
    this.availableOrganizations = const [],
    this.onOrganizationCreated,
    this.mode = TournamentWizardMode.create,
    this.initialTournament,
    this.existingTournamentId,
    this.firestoreService,
    this.canEdit = true,
  });

  bool get isEditMode =>
      mode == TournamentWizardMode.edit ||
      initialTournament != null ||
      (existingTournamentId != null && existingTournamentId!.isNotEmpty);

  @override
  State<TournamentSetupWizardScreen> createState() => _TournamentSetupWizardScreenState();
}

class _TournamentSetupWizardScreenState extends State<TournamentSetupWizardScreen> {
  int _step = 0;
  bool _isLoadingRemote = false;
  String? _loadError;
  Tournament? _baselineTournament;
  TournamentEditImpactReport? _impactReport;
  String? _lastImportSummary;

  // Step 1: Tournament Details
  late String _tournamentId;
  late String _selectedOrgId;
  late List<Organization> _organizations;
  final _nameCtrl = TextEditingController();
  final _venueCtrl = TextEditingController();
  final _pinCtrl = TextEditingController(text: Tournament.generateSessionPin());
  final _descCtrl = TextEditingController();
  final _organizerCtrl = TextEditingController();
  String _competitionType = AthleticsCatalogue.competitionTypes.first;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 1));

  // Step 2: Track & Venue Configuration
  String _trackType = '400m';
  int _laneCount = 8;
  int _maxAthletesPerHeat = 8;
  bool _staggeredStart = true;
  final Set<String> _selectedFieldAreas = {'Long Jump Pit A', 'High Jump Mat'};

  // Step 3: Categories
  final List<String> _categories = [];
  final _newCatCtrl = TextEditingController();

  // Step 4: Events per Category
  final List<Map<String, dynamic>> _eventSpecs = [];
  String? _selectedCatForNewEvent;
  final _newDiscCtrl = TextEditingController();
  final _newDistCtrl = TextEditingController();
  AthleticsEventGroup _selectedCatalogueGroup = AthleticsEventGroup.sprint;

  // Step 5: Participants
  final List<Participant> _participants = [];
  final _pNameCtrl = TextEditingController();
  final _pBibCtrl = TextEditingController();
  final _pTeamCtrl = TextEditingController();
  final _pSeedCtrl = TextEditingController();
  String? _pCategory;

  // Step 6: Format & Qualification Rules
  QualificationType _qualificationType = QualificationType.topNPlusFastestRemaining;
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
    if (widget.initialTournament != null) {
      _tournamentId = widget.initialTournament!.id;
      _hydrateFromTournament(widget.initialTournament!);
    } else if (widget.isEditMode &&
        widget.existingTournamentId != null &&
        widget.existingTournamentId!.isNotEmpty) {
      _tournamentId = widget.existingTournamentId!;
      _loadTournamentById(widget.existingTournamentId!);
    } else {
      _tournamentId = Tournament.generateTournamentId();
    }
  }

  Future<void> _loadTournamentById(String id) async {
    if (widget.firestoreService == null) {
      setState(() => _loadError = 'Unable to load tournament $id without Firestore.');
      return;
    }
    setState(() {
      _isLoadingRemote = true;
      _loadError = null;
    });
    try {
      final loaded = await widget.firestoreService!.getTournamentById(id);
      if (!mounted) return;
      if (loaded == null) {
        setState(() {
          _isLoadingRemote = false;
          _loadError = 'Tournament "$id" was not found.';
        });
        return;
      }
      setState(() {
        _hydrateFromTournament(loaded);
        _isLoadingRemote = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingRemote = false;
        _loadError = 'Failed to load tournament: $e';
      });
    }
  }

  void _hydrateFromTournament(Tournament t) {
    _baselineTournament = t;
    _tournamentId = t.id; // Never generate a new tournament ID in Edit Mode
    _selectedOrgId = t.orgId.isNotEmpty ? t.orgId : _selectedOrgId;
    _nameCtrl.text = t.name;
    _venueCtrl.text = t.venue;
    _pinCtrl.text = t.sessionPin;
    _descCtrl.text = t.description;
    _organizerCtrl.text = t.organizerName;
    if (AthleticsCatalogue.competitionTypes.contains(t.competitionType)) {
      _competitionType = t.competitionType;
    }
    _startDate = t.startDate;
    _endDate = t.endDate;

    _trackType = t.trackConfig.trackType;
    _laneCount = t.laneCount;
    _maxAthletesPerHeat = t.trackConfig.maxAthletesPerHeat;
    _staggeredStart = t.trackConfig.staggeredStartSupported;
    _selectedFieldAreas
      ..clear()
      ..addAll(t.trackConfig.fieldAreas);

    _categories
      ..clear()
      ..addAll(t.categories.map((c) => c.name));
    for (final ev in t.events) {
      if (!_categories.contains(ev.categoryName)) {
        _categories.add(ev.categoryName);
      }
    }

    _eventSpecs.clear();
    for (final ev in t.events) {
      _eventSpecs.add({
        'existingEventId': ev.id,
        'category': ev.categoryName,
        'discipline': ev.discipline,
        'distance': ev.distanceMeters,
        'sportType': ev.sportType,
        'isFieldEvent': ev.isFieldEvent,
        'isRelay': ev.isRelay,
        'laneBased': ev.laneBased,
        'staggeredStart': ev.staggeredStart,
      });
    }

    _participants
      ..clear()
      ..addAll(t.participants);

    if (t.events.isNotEmpty) {
      final firstRule = t.events.first.qualificationRule;
      _qualificationType = firstRule.type;
      _qualifiersPerHeat = firstRule.qualifiersPerHeat;
      _fastestAdditional = firstRule.fastestAdditionalCount;
      _seedingMode = t.events.first.seedingMode;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _venueCtrl.dispose();
    _pinCtrl.dispose();
    _descCtrl.dispose();
    _organizerCtrl.dispose();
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
              // Support both full templates (with DOB) and the quick 6-column wizard template
              final firstLine = raw.split('\n').first.toLowerCase();
              final normalizedRaw = firstLine.contains('dob') || firstLine.contains('birth')
                  ? raw
                  : raw
                      .split('\n')
                      .asMap()
                      .entries
                      .map((e) => e.key == 0 ? '${e.value},DOB' : '${e.value},2010-01-01')
                      .join('\n');
              final preview = ParticipantImportService.buildParticipantPreview(
                rawInput: normalizedRaw,
                tournament: Tournament(
                  id: _tournamentId,
                  orgId: _selectedOrgId,
                  name: _nameCtrl.text.trim(),
                  venue: _venueCtrl.text.trim(),
                  startDate: _startDate,
                  endDate: _endDate,
                  participants: _participants,
                ),
                organizationId: _selectedOrgId,
                source: NominationSource.csvImport,
              );
              final imported = <Participant>[];
              for (final row in preview.importableRows) {
                final p = row.participant!;
                final cat = (p.category != null && p.category!.isNotEmpty)
                    ? p.category!
                    : (_categories.isNotEmpty ? _categories.first : 'Open');
                if (!_categories.contains(cat)) {
                  _categories.add(cat);
                }
                imported.add(p.copyWith(category: cat));
              }
              if (imported.isNotEmpty) {
                setState(() {
                  _participants.addAll(imported);
                  _lastImportSummary =
                      'Added ${imported.length} athlete(s). Rejected: ${preview.rejectedCount}, Warnings: ${preview.warningCount}.';
                });
              } else {
                setState(() {
                  _lastImportSummary =
                      'No athletes added. Rejected: ${preview.rejectedCount}, Warnings: ${preview.warningCount}.';
                });
              }
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  Tournament _buildTournament() {
    final baseline = _baselineTournament;
    final trnId = baseline?.id ?? _tournamentId;
    final cats = <EventCategory>[];
    final catIdMap = <String, String>{};
    for (int i = 0; i < _categories.length; i++) {
      final cName = _categories[i];
      final existingCat = baseline?.categories
          .where((c) => c.name.toLowerCase() == cName.toLowerCase())
          .firstOrNull;
      final cId = existingCat?.id ?? '${trnId}_cat_$i';
      catIdMap[cName] = cId;
      cats.add(existingCat ?? EventCategory(id: cId, eventId: trnId, name: cName));
    }

    final rule = QualificationRule(
      type: _qualificationType,
      qualifiersPerHeat: _qualifiersPerHeat,
      fastestAdditionalCount: _fastestAdditional,
      totalTargetFinalists: _laneCount,
    );

    final trackConfig = MeetTrackConfig(
      trackType: _trackType,
      trackLengthMeters: _trackType == '100m' ? 100 : (_trackType == '200m' ? 200 : 400),
      laneCount: _laneCount,
      laneNumbers: List.generate(_laneCount, (i) => i + 1),
      maxAthletesPerHeat: _maxAthletesPerHeat,
      staggeredStartSupported: _staggeredStart,
      fieldAreas: _selectedFieldAreas.toList(),
    );

    final existingEventsById = {
      if (baseline != null)
        for (final e in baseline.events) e.id: e,
    };

    final events = <TournamentEvent>[];
    for (int i = 0; i < _eventSpecs.length; i++) {
      final spec = _eventSpecs[i];
      final existingId = spec['existingEventId'] as String?;
      final existingEvent =
          existingId != null ? existingEventsById[existingId] : null;

      // Preserve protected events (with registrations, locked heats, started/completed races, or results) untouched
      if (baseline != null &&
          existingEvent != null &&
          TournamentEditGuard.isEventProtected(baseline, existingEvent)) {
        events.add(existingEvent);
        continue;
      }

      final catName = spec['category'] as String;
      final disc = spec['discipline'] as String;
      final dist = spec['distance'] as int;
      final isField = spec['isFieldEvent'] as bool? ?? false;
      final isRelay = spec['isRelay'] as bool? ?? false;
      final laneBased = spec['laneBased'] as bool? ?? !isField;
      final staggered = spec['staggeredStart'] as bool? ?? false;
      final sportType = spec['sportType'] as String? ??
          (isField ? 'FIELD' : (isRelay ? 'RELAY' : 'ATHLETICS'));
      final evId = existingEvent?.id ?? '${trnId}_ev_${DateTime.now().microsecondsSinceEpoch}_$i';
      final rId = '${evId}_r1';

      final catParticipants = _participants.where((p) => p.category == catName).toList();
      final rawHeats = HeatGenerator.generateHeats(
        raceId: evId,
        participants: catParticipants,
        laneCount: _laneCount,
        maxAthletesPerHeat: _maxAthletesPerHeat,
        laneBased: laneBased,
        mode: _seedingMode,
      );
      final roundType = (_qualificationType == QualificationType.directFinal || rawHeats.length <= 1)
          ? RoundType.finalRound
          : RoundType.preliminary;
      final heats = rawHeats
          .map((h) => h.copyWith(roundId: rId, roundType: roundType, totalHeats: rawHeats.length))
          .toList();

      events.add(
        TournamentEvent(
          id: evId,
          tournamentId: trnId,
          categoryId: catIdMap[catName] ?? existingEvent?.categoryId ?? 'cat_default',
          categoryName: catName,
          discipline: disc,
          distanceMeters: dist,
          sportType: sportType,
          isFieldEvent: isField,
          isRelay: isRelay,
          laneBased: laneBased,
          staggeredStart: staggered,
          qualificationRule: rule,
          seedingMode: _seedingMode,
          scheduledTime: existingEvent?.scheduledTime ?? _startDate.add(Duration(minutes: i * 15)),
          genderEligibility: existingEvent?.genderEligibility ?? 'Open',
          ageCategoryId: existingEvent?.ageCategoryId,
          facilityName: existingEvent?.facilityName,
          maxAthletesPerHeat: existingEvent?.maxAthletesPerHeat,
          eventStatus: existingEvent?.eventStatus ?? EventStatus.openForRegistration,
          measurementMode: existingEvent?.measurementMode ?? (isField ? 'distance' : 'time'),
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

    final normalizedParticipants = _participants
        .map((p) => Participant(
              id: p.id,
              eventId: trnId,
              organizationId: p.organizationId ?? _selectedOrgId,
              athleteId: p.athleteId,
              name: p.name,
              gender: p.gender,
              dob: p.dob,
              teamName: p.teamName,
              teamColorHex: p.teamColorHex,
              bibNumber: p.bibNumber,
              category: p.category,
              status: p.status,
              qrPayload: p.qrPayload,
              seedTimeSeconds: p.seedTimeSeconds,
              contactPhone: p.contactPhone,
              contactEmail: p.contactEmail,
              nominationSource: p.nominationSource,
              registrationStatus: p.registrationStatus,
            ))
        .toList();

    final base = baseline ??
        Tournament(
          id: trnId,
          orgId: _selectedOrgId,
          name: _nameCtrl.text.trim().isEmpty ? 'Untitled Meet' : _nameCtrl.text.trim(),
          venue: _venueCtrl.text.trim().isEmpty ? 'Main Track' : _venueCtrl.text.trim(),
          startDate: _startDate,
          endDate: _endDate,
        );

    return base.copyWith(
      name: _nameCtrl.text.trim().isEmpty ? 'Untitled Meet' : _nameCtrl.text.trim(),
      venue: _venueCtrl.text.trim().isEmpty ? 'Main Track' : _venueCtrl.text.trim(),
      laneCount: _laneCount,
      startDate: _startDate,
      endDate: _endDate,
      description: _descCtrl.text.trim(),
      competitionType: _competitionType,
      organizerName: _organizerCtrl.text.trim(),
      trackConfig: trackConfig,
      sessionPin: _pinCtrl.text.trim().isEmpty
          ? (baseline?.sessionPin ?? Tournament.generateSessionPin())
          : _pinCtrl.text.trim(),
      categories: cats,
      events: events,
      participants: normalizedParticipants,
    );
  }

  void _generatePreview() {
    final t = _buildTournament();
    TournamentEditImpactReport? report;
    if (_baselineTournament != null) {
      final remainingEventIds = _eventSpecs
          .map((s) => s['existingEventId'] as String?)
          .whereType<String>()
          .toSet();
      report = TournamentEditGuard.evaluateImpact(
        baseline: _baselineTournament!,
        newLaneCount: _laneCount,
        newMaxPerHeat: _maxAthletesPerHeat,
        editedParticipants: _participants,
        remainingEventIds: remainingEventIds,
      );
    }
    setState(() {
      _previewEvents = t.events;
      _impactReport = report;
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
        title: Text(
          widget.isEditMode ? 'Edit Tournament Setup' : 'Meet Setup Wizard',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: surfaceBg,
      ),
      body: SafeArea(
        top: false,
        child: _isLoadingRemote
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _loadError!,
                        style: const TextStyle(color: TrueLapColors.falseStartRed),
                      ),
                    ),
                  )
                : Column(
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
                      label: Text(
                        widget.isEditMode ? 'Save Changes' : 'Create & Open Race Control',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: (!widget.canEdit ||
                              (_impactReport?.hasBlockingErrors == true))
                          ? null
                          : () {
                              final saved = _buildTournament();
                              Navigator.of(context).pop(saved);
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
                labelText: 'Meet / Tournament Name *',
                hintText: 'e.g. Annual Sports Meet 2027',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('wizard_tournament_venue'),
              controller: _venueCtrl,
              decoration: const InputDecoration(
                labelText: 'Venue / Stadium',
                hintText: 'e.g. Main Synthetic Track A',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _competitionType,
                    decoration: const InputDecoration(
                      labelText: 'Competition Type',
                      border: OutlineInputBorder(),
                    ),
                    items: AthleticsCatalogue.competitionTypes
                        .map((t) => DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _competitionType = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('wizard_tournament_pin'),
                    controller: _pinCtrl,
                    decoration: const InputDecoration(labelText: 'Session PIN (6-digit)', border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _organizerCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Meet Organizer (Optional)',
                      hintText: 'e.g. Athletics Director',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.date_range, size: 18),
                  label: Text(
                    '${_startDate.day}/${_startDate.month} - ${_endDate.day}/${_endDate.month}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () async {
                    final range = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2035),
                      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
                    );
                    if (range != null && mounted) {
                      setState(() {
                        _startDate = range.start;
                        _endDate = range.end;
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (Optional)',
                hintText: 'Notes, qualifying standards, or instructions',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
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
            Text('Track & Venue Configuration', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            Text('Track Type', style: TextStyle(color: onSurface, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: ['400m', '200m', '100m', 'Custom'].map((type) {
                return ChoiceChip(
                  label: Text(type == 'Custom' ? 'Custom Track' : '$type Standard'),
                  selected: _trackType == type,
                  onSelected: (_) => setState(() => _trackType = type),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text('Number of Lanes', style: TextStyle(color: onSurface, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: List.generate(9, (i) => i + 2).map((count) {
                return ChoiceChip(
                  label: Text('$count Lanes'),
                  selected: _laneCount == count,
                  onSelected: (_) => setState(() {
                    _laneCount = count;
                    if (_maxAthletesPerHeat > count) _maxAthletesPerHeat = count;
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Max Athletes per Heat: $_maxAthletesPerHeat',
                    style: TextStyle(color: onSurface, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                DropdownButton<int>(
                  value: _maxAthletesPerHeat,
                  items: List.generate(12, (i) => i + 2)
                      .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _maxAthletesPerHeat = v);
                  },
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Staggered Start Lanes (200m, 400m, Relays)'),
              value: _staggeredStart,
              onChanged: (v) => setState(() => _staggeredStart = v),
            ),
            const SizedBox(height: 8),
            Text('Available Field Event Areas', style: TextStyle(color: onSurface, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: AthleticsCatalogue.defaultFieldAreas.map((area) {
                final selected = _selectedFieldAreas.contains(area);
                return FilterChip(
                  label: Text(area, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  onSelected: (val) => setState(() {
                    if (val) {
                      _selectedFieldAreas.add(area);
                    } else {
                      _selectedFieldAreas.remove(area);
                    }
                  }),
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
            const SizedBox(height: 8),
            Text('Quick Presets (tap to add)', style: TextStyle(color: onSurface.withValues(alpha: 0.7), fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: AthleticsCatalogue.presetCategories.map((preset) {
                final added = _categories.contains(preset);
                return FilterChip(
                  label: Text(preset, style: const TextStyle(fontSize: 11)),
                  selected: added,
                  onSelected: (sel) => setState(() {
                    if (sel && !_categories.contains(preset)) {
                      _categories.add(preset);
                      _selectedCatForNewEvent ??= preset;
                      _pCategory ??= preset;
                    } else if (!sel) {
                      _categories.remove(preset);
                      _eventSpecs.removeWhere((e) => e['category'] == preset);
                    }
                  }),
                );
              }).toList(),
            ),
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
                        _pCategory ??= val;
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
                  'No categories added yet. Tap presets above or enter a custom category and tap Add.',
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
        final groupEvents = AthleticsCatalogue.events
            .where((e) => e.group == _selectedCatalogueGroup)
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Events Under Each Category', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: activeCategory,
              decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
              items: _categories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedCatForNewEvent = v);
              },
            ),
            const SizedBox(height: 12),
            Text('Athletics Event Catalogue (tap to add)', style: TextStyle(color: onSurface, fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: AthleticsEventGroup.values.map((grp) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(grp.label, style: const TextStyle(fontSize: 11)),
                      selected: _selectedCatalogueGroup == grp,
                      onSelected: (_) => setState(() => _selectedCatalogueGroup = grp),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: groupEvents.map((tpl) {
                final exists = _eventSpecs.any(
                  (e) => e['category'] == activeCategory && e['discipline'] == tpl.name,
                );
                return FilterChip(
                  label: Text(tpl.name, style: const TextStyle(fontSize: 12)),
                  selected: exists,
                  onSelected: (sel) => setState(() {
                    if (sel && !exists) {
                      _eventSpecs.add({
                        'category': activeCategory,
                        'discipline': tpl.name,
                        'distance': tpl.distanceMeters,
                        'sportType': tpl.sportType,
                        'isFieldEvent': tpl.isFieldEvent,
                        'isRelay': tpl.isRelay,
                        'laneBased': tpl.laneBased,
                        'staggeredStart': tpl.staggeredStart,
                      });
                    } else if (!sel) {
                      _eventSpecs.removeWhere(
                        (e) => e['category'] == activeCategory && e['discipline'] == tpl.name,
                      );
                    }
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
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
                    'No events configured yet. Tap catalogue events above or add a custom event.',
                    style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                  ),
                ),
              )
            else
              ..._eventSpecs.asMap().entries.map((entry) {
                final idx = entry.key;
                final spec = entry.value;
                final isField = spec['isFieldEvent'] == true;
                final isRelay = spec['isRelay'] == true;
                final tag = isField ? 'Field' : (isRelay ? 'Relay' : '${spec['distance']}m');
                return ListTile(
                  dense: true,
                  title: Text('${spec['category']} — ${spec['discipline']}', style: TextStyle(color: onSurface)),
                  subtitle: Text(tag, style: const TextStyle(color: TrueLapColors.textMuted)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: TrueLapColors.falseStartRed, size: 18),
                    onPressed: () => setState(() => _eventSpecs.removeAt(idx)),
                  ),
                );
              }),
          ],
        );
      case 4:
        final selectedFilter = _pCategory == 'All'
            ? 'All'
            : ((_pCategory != null && _categories.contains(_pCategory))
                ? _pCategory!
                : (_categories.isNotEmpty ? _categories.first : 'All'));
        final athleteCatForAdd = selectedFilter == 'All'
            ? (_categories.isNotEmpty ? _categories.first : 'Open')
            : selectedFilter;
        final visibleParticipants = selectedFilter == 'All'
            ? _participants
            : _participants.where((p) => (p.category ?? '') == selectedFilter).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    selectedFilter == 'All'
                        ? 'Athletes (${_participants.length})'
                        : 'Athletes (${visibleParticipants.length} of ${_participants.length})',
                    style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16),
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
            if (_lastImportSummary != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: TrueLapColors.emeraldVerified.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _lastImportSummary!,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            if (_categories.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: const Key('dropdown_wizard_athlete_category'),
                isExpanded: true,
                initialValue: selectedFilter,
                decoration: const InputDecoration(
                  labelText: 'Category Filter / Assign to Category',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(value: 'All', child: Text('All')),
                  ..._categories.map(
                    (c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _pCategory = v);
                },
              ),
              const SizedBox(height: 8),
            ],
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
                    final b = _pBibCtrl.text.trim().isNotEmpty
                        ? _pBibCtrl.text.trim()
                        : '${101 + _participants.length}';
                    if (n.isNotEmpty) {
                      final candidate = Participant(
                        id: 'p_${DateTime.now().millisecondsSinceEpoch}_${_participants.length}',
                        eventId: _tournamentId,
                        organizationId: _selectedOrgId,
                        athleteId: 'ATH_${_tournamentId}_$b',
                        name: n,
                        gender: 'Open',
                        dob: '2010-01-01',
                        teamName: _pTeamCtrl.text.trim().isEmpty ? 'Independent' : _pTeamCtrl.text.trim(),
                        bibNumber: b,
                        category: athleteCatForAdd,
                        status: AthleteStatus.checkedIn,
                        seedTimeSeconds: double.tryParse(_pSeedCtrl.text.trim()),
                      );
                      final dup = AgeEligibilityService.checkDuplicateParticipant(
                        candidate: candidate,
                        existing: _participants,
                      );
                      if (dup.isHardDuplicate) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(dup.hardReason ?? 'Duplicate athlete detected.'),
                            backgroundColor: TrueLapColors.falseStartRed,
                          ),
                        );
                        return;
                      }
                      setState(() {
                        _participants.add(candidate);
                        _pNameCtrl.clear();
                        _pBibCtrl.clear();
                        _pSeedCtrl.clear();
                      });
                      if (dup.warnings.isNotEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(dup.warnings.first)),
                        );
                      }
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pTeamCtrl,
                    decoration: const InputDecoration(labelText: 'Team / School (Optional)', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pSeedCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Seed Time (s, Optional)', border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (visibleParticipants.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    selectedFilter == 'All'
                        ? 'No athletes added yet.'
                        : 'No athletes in "$selectedFilter" yet.',
                    style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                  ),
                ),
              )
            else
              ...visibleParticipants.map((p) => ListTile(
                    dense: true,
                    leading: CircleAvatar(radius: 14, child: Text(p.bibNumber, style: const TextStyle(fontSize: 10))),
                    title: Text(p.name, style: TextStyle(color: onSurface, fontSize: 13)),
                    subtitle: Text('${p.category ?? ''} • ${p.teamName}', style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11)),
                    trailing: IconButton(
                      icon: const Icon(Icons.close, size: 16, color: TrueLapColors.falseStartRed),
                      onPressed: () => setState(() => _participants.removeWhere((x) => x.id == p.id)),
                    ),
                  )),
          ],
        );
      case 5:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Qualification & Seeding Rules', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            DropdownButtonFormField<QualificationType>(
              isExpanded: true,
              initialValue: _qualificationType,
              decoration: const InputDecoration(labelText: 'Final Qualification Method', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(
                  value: QualificationType.topNPlusFastestRemaining,
                  child: Text('Top N per heat + Fastest N overall (Q + q)', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: QualificationType.topNPerHeat,
                  child: Text('Top N from each heat (Q)', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: QualificationType.fastestOverall,
                  child: Text('Fastest N overall across heats (q)', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: QualificationType.directFinal,
                  child: Text('Direct Final (No heats)', overflow: TextOverflow.ellipsis),
                ),
                DropdownMenuItem(
                  value: QualificationType.manualJudge,
                  child: Text('Organizer-Selected Finalists', overflow: TextOverflow.ellipsis),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _qualificationType = v);
              },
            ),
            const SizedBox(height: 12),
            if (_qualificationType == QualificationType.topNPerHeat ||
                _qualificationType == QualificationType.topNPlusFastestRemaining)
              Row(
                children: [
                  Expanded(child: Text('Direct Qualifiers per Heat (Q)', style: TextStyle(color: onSurface))),
                  DropdownButton<int>(
                    value: _qualifiersPerHeat,
                    items: [1, 2, 3, 4].map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _qualifiersPerHeat = v);
                    },
                  ),
                ],
              ),
            if (_qualificationType == QualificationType.topNPlusFastestRemaining)
              Row(
                children: [
                  Expanded(child: Text('Fastest Time Qualifiers (q)', style: TextStyle(color: onSurface))),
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
                ButtonSegment(
                  value: SeedingMode.serpentine,
                  label: Text('Serpentine', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                ButtonSegment(
                  value: SeedingMode.randomWithTeamSeparation,
                  label: Text('Team Separated', maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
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
            Text(
              widget.isEditMode
                  ? 'Review Changes & Competition Data Impact'
                  : 'Generated Heats & Schedule Preview',
              style: const TextStyle(color: TrueLapColors.emeraldVerified, fontWeight: FontWeight.bold, fontSize: 16),
            ),
            if (_impactReport != null) ...[
              const SizedBox(height: 10),
              Card(
                color: _impactReport!.hasBlockingErrors
                    ? TrueLapColors.falseStartRed.withValues(alpha: 0.12)
                    : (_impactReport!.hasWarnings
                        ? TrueLapColors.amberWarning.withValues(alpha: 0.12)
                        : TrueLapColors.emeraldVerified.withValues(alpha: 0.12)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Preserved: ${_impactReport!.preservedLockedHeats} locked heat(s), '
                        '${_impactReport!.preservedStartedOrCompletedHeats} started/completed race(s), '
                        '${_impactReport!.preservedParticipantsCount} existing athlete(s) '
                        '(+${_impactReport!.addedParticipantsCount} new).',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      ..._impactReport!.blockingErrors.map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('⛔ $e',
                              style: const TextStyle(color: TrueLapColors.falseStartRed, fontSize: 12)),
                        ),
                      ),
                      ..._impactReport!.warnings.map(
                        (w) => Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('⚠ $w',
                              style: const TextStyle(color: TrueLapColors.amberWarning, fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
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
                  child: ExpansionTile(
                    title: Text('${ev.categoryName} — ${ev.discipline}', style: TextStyle(color: onSurface, fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${heats.length} Heat(s) • ${heats.fold<int>(0, (sum, h) => sum + h.lanes.length)} Athletes • ${ev.rounds.isNotEmpty ? ev.rounds.first.displayName : 'Final'}',
                      style: const TextStyle(color: TrueLapColors.textMuted),
                    ),
                    children: heats.map((h) => ListTile(
                      dense: true,
                      title: Text('Heat ${h.heatNumber}', style: TextStyle(color: onSurface, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        h.lanes.isEmpty
                            ? 'No athletes assigned yet'
                            : h.lanes.map((l) => 'L${l.laneNumber}: #${l.bibNumber} ${l.participantName}').join(' · '),
                        style: const TextStyle(fontSize: 11),
                      ),
                    )).toList(),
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
