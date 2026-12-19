import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';

class EventSetupWizardScreen extends StatefulWidget {
  final String organizationId;
  final String organizationName;
  final FirestoreService firestoreService;
  final bool isProductionMode;

  const EventSetupWizardScreen({
    super.key,
    required this.organizationId,
    required this.organizationName,
    required this.firestoreService,
    this.isProductionMode = false,
  });

  @override
  State<EventSetupWizardScreen> createState() => _EventSetupWizardScreenState();
}

class _EventSetupWizardScreenState extends State<EventSetupWizardScreen> {
  int _currentStep = 0;

  // Step 1: Event Details
  final _nameCtrl = TextEditingController();
  final _venueCtrl = TextEditingController();
  final _pinCtrl = TextEditingController(text: Tournament.generateSessionPin());
  String _eventType = 'Athletics Meet';
  int _laneCount = 8;
  final DateTime _startDate = DateTime.now();
  final DateTime _endDate = DateTime.now().add(const Duration(days: 2));

  // Step 2: Track & Lane Availability
  late List<bool> _laneAvailability;

  // Step 3: Categories & Races
  final List<String> _categories = [];
  final List<Map<String, String>> _configuredRaces = [];

  // Step 4: Athletes allocated per category
  final Map<String, List<Participant>> _allocatedAthletes = {};

  // Step 5: Heats Preview
  final Map<String, List<Heat>> _generatedHeatsMap = {};

  final List<String> _eventTypes = [
    'Annual Sports Day',
    'Athletics Meet',
    'School Sports Competition',
    'College Sports Meet',
    'Corporate Sports Day',
    'Inter-School Competition',
    'Inter-College Competition',
    'Academy Championship',
    'Community Sports Event',
    'District Athletics Meet',
    'State-Level Competition',
    'Custom Event',
  ];

  @override
  void initState() {
    super.initState();
    if (!widget.isProductionMode) {
      _nameCtrl.text = 'Inter-School Athletics Championship';
      _venueCtrl.text = 'National Stadium Track A';
      _categories.addAll(['Boys U16', 'Girls U16', 'Boys U14', 'Girls U14']);
      _configuredRaces.addAll([
        {'category': 'Boys U16', 'discipline': '100m Sprint', 'distance': '100'},
        {'category': 'Girls U16', 'discipline': '100m Sprint', 'distance': '100'},
        {'category': 'Boys U16', 'discipline': '200m Dash', 'distance': '200'},
      ]);
    }
    _laneAvailability = List.generate(_laneCount, (_) => true);
    _loadCentralAthletes();
  }

  Future<void> _loadCentralAthletes() async {
    if (widget.isProductionMode) {
      _allocatedAthletes.clear();
      return;
    }
    _allocatedAthletes['Boys U16'] = [
      Participant(id: 'p1', eventId: '', organizationId: widget.organizationId, name: 'Arjun Sharma', bibNumber: '101', gender: 'M', dob: '2008-01-01', teamName: 'Red House', category: 'Boys U16', seedTimeSeconds: 11.45),
      Participant(id: 'p2', eventId: '', organizationId: widget.organizationId, name: 'Rahul Verma', bibNumber: '102', gender: 'M', dob: '2008-02-01', teamName: 'Blue House', category: 'Boys U16', seedTimeSeconds: 11.80),
      Participant(id: 'p3', eventId: '', organizationId: widget.organizationId, name: 'Karan Singh', bibNumber: '103', gender: 'M', dob: '2008-03-01', teamName: 'Green House', category: 'Boys U16', seedTimeSeconds: 11.95),
      Participant(id: 'p4', eventId: '', organizationId: widget.organizationId, name: 'David Kumar', bibNumber: '104', gender: 'M', dob: '2008-04-01', teamName: 'Gold House', category: 'Boys U16', seedTimeSeconds: 12.10),
      Participant(id: 'p5', eventId: '', organizationId: widget.organizationId, name: 'Amit Roy', bibNumber: '105', gender: 'M', dob: '2008-05-01', teamName: 'Red House', category: 'Boys U16', seedTimeSeconds: 12.25),
      Participant(id: 'p6', eventId: '', organizationId: widget.organizationId, name: 'Vikram Joshi', bibNumber: '106', gender: 'M', dob: '2008-06-01', teamName: 'Blue House', category: 'Boys U16', seedTimeSeconds: 12.40),
      Participant(id: 'p7', eventId: '', organizationId: widget.organizationId, name: 'Sunil Rao', bibNumber: '107', gender: 'M', dob: '2008-07-01', teamName: 'Green House', category: 'Boys U16', seedTimeSeconds: 12.50),
      Participant(id: 'p8', eventId: '', organizationId: widget.organizationId, name: 'Farhan Ali', bibNumber: '108', gender: 'M', dob: '2008-08-01', teamName: 'Gold House', category: 'Boys U16', seedTimeSeconds: 12.65),
      Participant(id: 'p9', eventId: '', organizationId: widget.organizationId, name: 'Rohan Mehra', bibNumber: '109', gender: 'M', dob: '2008-09-01', teamName: 'Red House', category: 'Boys U16', seedTimeSeconds: 12.80),
      Participant(id: 'p10', eventId: '', organizationId: widget.organizationId, name: 'Nikhil Das', bibNumber: '110', gender: 'M', dob: '2008-10-01', teamName: 'Blue House', category: 'Boys U16', seedTimeSeconds: 12.95),
    ];
    _allocatedAthletes['Girls U16'] = [
      Participant(id: 'g1', eventId: '', organizationId: widget.organizationId, name: 'Priya Sen', bibNumber: '201', gender: 'F', dob: '2008-01-01', teamName: 'Green House', category: 'Girls U16', seedTimeSeconds: 12.30),
      Participant(id: 'g2', eventId: '', organizationId: widget.organizationId, name: 'Sneha Patel', bibNumber: '202', gender: 'F', dob: '2008-02-01', teamName: 'Gold House', category: 'Girls U16', seedTimeSeconds: 12.60),
      Participant(id: 'g3', eventId: '', organizationId: widget.organizationId, name: 'Ananya Bose', bibNumber: '203', gender: 'F', dob: '2008-03-01', teamName: 'Red House', category: 'Girls U16', seedTimeSeconds: 12.85),
      Participant(id: 'g4', eventId: '', organizationId: widget.organizationId, name: 'Zoya Khan', bibNumber: '204', gender: 'F', dob: '2008-04-01', teamName: 'Blue House', category: 'Girls U16', seedTimeSeconds: 13.00),
    ];
  }

  void _generateAllHeats() {
    final availableLaneCount = _laneAvailability.where((a) => a).length;
    _generatedHeatsMap.clear();

    for (int i = 0; i < _configuredRaces.length; i++) {
      final race = _configuredRaces[i];
      final cat = race['category']!;
      final athletes = _allocatedAthletes[cat] ?? [];
      final raceKey = '${race['category']} - ${race['discipline']}';

      if (athletes.isNotEmpty) {
        final heats = HeatGenerator.generateHeats(
          raceId: 'race_temp_$i',
          participants: athletes,
          laneCount: availableLaneCount,
          mode: SeedingMode.serpentine,
        );
        _generatedHeatsMap[raceKey] = heats;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      appBar: AppBar(
        title: const Text('Event Setup Wizard'),
      ),
      body: SafeArea(
        top: false,
        child: Stepper(
        currentStep: _currentStep,
        type: MediaQuery.sizeOf(context).width < 600 ? StepperType.vertical : StepperType.horizontal,
        onStepContinue: () {
          if (_currentStep == 3) {
            _generateAllHeats();
          }
          if (_currentStep < 4) {
            setState(() => _currentStep++);
          } else {
            _finalizeEvent();
          }
        },
        onStepCancel: () {
          if (_currentStep > 0) {
            setState(() => _currentStep--);
          } else {
            Navigator.pop(context);
          }
        },
        steps: [
          Step(title: const Text('Details'), isActive: _currentStep >= 0, content: _buildDetailsStep()),
          Step(title: const Text('Tracks'), isActive: _currentStep >= 1, content: _buildTracksStep()),
          Step(title: const Text('Categories'), isActive: _currentStep >= 2, content: _buildCategoriesStep()),
          Step(title: const Text('Athletes'), isActive: _currentStep >= 3, content: _buildAthletesStep()),
          Step(title: const Text('Heats'), isActive: _currentStep >= 4, content: _buildHeatsStep()),
        ],
      ),
      ),
    );
  }

  Widget _buildDetailsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(labelText: 'Event Name', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _eventType,
          decoration: const InputDecoration(labelText: 'Event Type', border: OutlineInputBorder()),
          items: _eventTypes
              .map((t) => DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis)))
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _eventType = val);
          },
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _venueCtrl,
          decoration: const InputDecoration(labelText: 'Venue / Stadium', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _pinCtrl,
          maxLength: 6,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Event Session PIN (6 Digits)',
            helperText: 'Tied directly to this event. Starter & camera devices use this PIN or QR to join.',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.pin),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _laneCount,
                decoration: const InputDecoration(labelText: 'Track Lanes', border: OutlineInputBorder()),
                items: List.generate(9, (i) => i + 2)
                    .map((c) => DropdownMenuItem(value: c, child: Text('$c Lanes')))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _laneCount = val;
                      _laneAvailability = List.generate(val, (_) => true);
                    });
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTracksStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Track & Lane Availability',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
        ),
        const SizedBox(height: 8),
        const Text(
          'Mark any damaged, reserved, or unavailable lanes. TrueLap will automatically skip disabled lanes when balancing heats.',
          style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: List.generate(_laneCount, (i) {
            final laneNum = i + 1;
            final isAvailable = _laneAvailability[i];
            return InkWell(
              onTap: () {
                setState(() => _laneAvailability[i] = !_laneAvailability[i]);
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 100,
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: isAvailable ? TrueLapColors.darkSurface : Colors.redAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isAvailable ? TrueLapColors.electricBlue : Colors.redAccent,
                    width: 2,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      isAvailable ? Icons.check_circle : Icons.do_not_disturb_on,
                      color: isAvailable ? TrueLapColors.emeraldVerified : Colors.redAccent,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Lane $laneNum',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isAvailable ? 'AVAILABLE' : 'OFFLINE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isAvailable ? TrueLapColors.emeraldVerified : Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildCategoriesStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'Configured Categories & Races',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Race'),
              onPressed: _showAddRaceDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_configuredRaces.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'No races configured yet. Tap "Add Race" above to configure competition categories.',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
              ),
            ),
          )
        else
          ..._configuredRaces.map((r) {
            return Card(
              color: TrueLapColors.darkSurface,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.directions_run, color: TrueLapColors.cyanAccent),
                title: Text('${r['category']} — ${r['discipline']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${r['distance']} Meters • Qualification: Top 2 + 4 Fastest'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: TrueLapColors.textMuted),
                  onPressed: () {
                    setState(() => _configuredRaces.remove(r));
                  },
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildAthletesStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Central Repository Allocation', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text(
          'Athletes loaded from organization repository and allocated to active event categories.',
          style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        if (_allocatedAthletes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'No athletes allocated yet. Add athletes to categories to generate heats.',
                style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
              ),
            ),
          )
        else
          ..._allocatedAthletes.entries.map((entry) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: TrueLapColors.darkSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: TrueLapColors.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        entry.key,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: TrueLapColors.cyanAccent),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: TrueLapColors.electricBlue.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('${entry.value.length} Runners', style: const TextStyle(color: TrueLapColors.electricBlue, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: entry.value.map((p) {
                    return Chip(
                      label: Text('#${p.bibNumber} ${p.name} (${p.teamName})'),
                      backgroundColor: TrueLapColors.darkCard,
                    );
                  }).toList(),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildHeatsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Automated Heat Seeding Preview', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text(
          'Balanced serpentine seeding with World Athletics preferred lane allocations (4, 5, 3, 6, 2, 7, 1, 8).',
          style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        ..._generatedHeatsMap.entries.map((entry) {
          return Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: TrueLapColors.darkSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: TrueLapColors.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.key, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: TrueLapColors.goldMedal)),
                const SizedBox(height: 8),
                ...entry.value.map((h) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: TrueLapColors.darkCard,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Heat ${h.heatNumber} (${h.lanes.length} Athletes)', style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        ...h.lanes.map((l) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2.0),
                            child: Row(
                              children: [
                                Text('Lane ${l.laneNumber}:', style: const TextStyle(color: TrueLapColors.textMuted)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '#${l.bibNumber} ${l.participantName} (${l.teamName})',
                                    style: const TextStyle(fontWeight: FontWeight.w500),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  );
                }),
              ],
            ),
          );
        }),
      ],
    );
  }

  void _showAddRaceDialog() {
    String selectedCat = _categories.first;
    final disciplineCtrl = TextEditingController(text: '400m Run');
    final distanceCtrl = TextEditingController(text: '400');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        title: const Text('Add Race / Discipline'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: selectedCat,
              decoration: const InputDecoration(labelText: 'Category'),
              items: _categories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (val) {
                if (val != null) selectedCat = val;
              },
            ),
            const SizedBox(height: 10),
            TextField(controller: disciplineCtrl, decoration: const InputDecoration(labelText: 'Discipline Name')),
            const SizedBox(height: 10),
            TextField(controller: distanceCtrl, decoration: const InputDecoration(labelText: 'Distance (Meters)'), keyboardType: TextInputType.number),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _configuredRaces.add({
                  'category': selectedCat,
                  'discipline': disciplineCtrl.text.trim(),
                  'distance': distanceCtrl.text.trim(),
                });
              });
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _finalizeEvent() async {
    final eventId = 'evt_${DateTime.now().millisecondsSinceEpoch}';
    final pin = _pinCtrl.text.trim();
    final newEvent = Event(
      id: eventId,
      orgId: widget.organizationId,
      name: _nameCtrl.text.trim(),
      venue: _venueCtrl.text.trim(),
      laneCount: _laneCount,
      startDate: _startDate,
      endDate: _endDate,
      status: 'READY',
      sessionPin: pin.length == 6 ? pin : null,
    );

    // Save event
    await widget.firestoreService.saveEvent(newEvent);

    // Save track configs
    for (int i = 0; i < _laneCount; i++) {
      await widget.firestoreService.saveTrackConfiguration(
        TrackConfiguration(
          id: 'track_${eventId}_${i + 1}',
          eventId: eventId,
          trackNumber: i + 1,
          name: 'Lane ${i + 1}',
          isAvailable: _laneAvailability[i],
        ),
      );
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: TrueLapColors.emeraldVerified,
          content: Text('Event "${newEvent.name}" configured and activated successfully!'),
        ),
      );
      Navigator.pop(context);
    }
  }
}
