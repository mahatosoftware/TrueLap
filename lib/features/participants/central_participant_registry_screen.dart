import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

class CentralParticipantRegistryScreen extends StatefulWidget {
  final String organizationId;
  final String organizationName;
  final FirestoreService firestoreService;

  const CentralParticipantRegistryScreen({
    super.key,
    required this.organizationId,
    required this.organizationName,
    required this.firestoreService,
  });

  @override
  State<CentralParticipantRegistryScreen> createState() => _CentralParticipantRegistryScreenState();
}

class _CentralParticipantRegistryScreenState extends State<CentralParticipantRegistryScreen> {
  String _searchQuery = '';
  String _selectedCategoryFilter = 'ALL';
  final Set<String> _selectedParticipantIds = {};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: TrueLapColors.softTint(
                  context,
                  TrueLapColors.indigo,
                  lightPastel: TrueLapColors.pastelIndigo,
                ),
                borderRadius: BorderRadius.circular(TrueLapTokens.radiusSm),
              ),
              child: const Icon(Icons.groups_rounded, color: TrueLapColors.indigo, size: 17),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${widget.organizationName} — Participant Registry',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Bulk Import CSV',
            icon: const Icon(Icons.upload_file, color: TrueLapColors.indigo),
            onPressed: () => _showBulkImportDialog(context),
          ),
          IconButton(
            tooltip: 'Add Single Athlete',
            icon: const Icon(Icons.person_add, color: TrueLapColors.freshGreen),
            onPressed: () => _showAddParticipantDialog(context),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: StreamBuilder<List<Participant>>(
        stream: widget.firestoreService.streamCentralParticipants(widget.organizationId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final allParticipants = snapshot.data ?? [];
          final categories = {'ALL', ...allParticipants.map((p) => p.category ?? 'Unassigned').where((c) => c.isNotEmpty)};

          final filtered = allParticipants.where((p) {
            final matchesQuery = p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                p.bibNumber.contains(_searchQuery) ||
                p.teamName.toLowerCase().contains(_searchQuery.toLowerCase());
            final matchesCategory = _selectedCategoryFilter == 'ALL' || (p.category ?? 'Unassigned') == _selectedCategoryFilter;
            return matchesQuery && matchesCategory;
          }).toList();

          return Column(
            children: [
              // Search & Filter Bar
              _buildFilterHeader(categories),
              // Selection Action Bar
              if (_selectedParticipantIds.isNotEmpty) _buildSelectionActionBar(allParticipants),
              // Athlete List
              Expanded(
                child: filtered.isEmpty
                    ? _buildEmptyState()
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(color: TrueLapColors.cardBorder, height: 1),
                        itemBuilder: (context, index) {
                          final athlete = filtered[index];
                          final isSelected = _selectedParticipantIds.contains(athlete.id);
                          return _buildParticipantTile(athlete, isSelected);
                        },
                      ),
              ),
            ],
          );
        },
      ),
      ),
    );
  }

  Widget _buildFilterHeader(Set<String> categories) {
    return Container(
      padding: const EdgeInsets.all(12),
      color: TrueLapColors.darkSurface,
      child: Column(
        children: [
          TextField(
            decoration: InputDecoration(
              hintText: 'Search by athlete name, bib #, or team/house...',
              prefixIcon: const Icon(Icons.search, color: TrueLapColors.textMuted),
              filled: true,
              fillColor: TrueLapColors.darkCard,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onChanged: (val) => setState(() => _searchQuery = val),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categories.map((cat) {
                final isSelected = _selectedCategoryFilter == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: FilterChip(
                    label: Text(cat),
                    selected: isSelected,
                    selectedColor: TrueLapColors.electricBlue.withValues(alpha: 0.3),
                    checkmarkColor: TrueLapColors.electricBlue,
                    onSelected: (_) => setState(() => _selectedCategoryFilter = cat),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionActionBar(List<Participant> all) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: TrueLapColors.electricBlue.withValues(alpha: 0.15),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '${_selectedParticipantIds.length} athletes selected',
            style: const TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.electricBlue),
          ),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _selectedParticipantIds.clear()),
                child: const Text('Deselect All', style: TextStyle(color: TrueLapColors.textMuted)),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
                icon: const Icon(Icons.add_task, size: 18),
                label: const Text('Allocate to Race'),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Selected ${_selectedParticipantIds.length} athletes ready for race assignment.')),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantTile(Participant athlete, bool isSelected) {
    return ListTile(
      leading: Checkbox(
        value: isSelected,
        activeColor: TrueLapColors.electricBlue,
        onChanged: (val) {
          setState(() {
            if (val == true) {
              _selectedParticipantIds.add(athlete.id);
            } else {
              _selectedParticipantIds.remove(athlete.id);
            }
          });
        },
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: TrueLapColors.darkCard,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: TrueLapColors.cardBorder),
            ),
            child: Text('#${athlete.bibNumber}', style: const TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.goldMedal)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              athlete.name,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16),
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4.0),
        child: Row(
          children: [
            Text('${athlete.teamName} • ${athlete.category ?? "Open"} • Gender: ${athlete.gender}', style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 13)),
            if (athlete.seedTimeSeconds != null) ...[
              const SizedBox(width: 8),
              Text('Seed: ${athlete.seedTimeSeconds!.toStringAsFixed(2)}s', style: const TextStyle(color: TrueLapColors.cyanAccent, fontSize: 13)),
            ],
          ],
        ),
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: TrueLapColors.emeraldVerified.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Text('REGISTRY', style: TextStyle(color: TrueLapColors.emeraldVerified, fontSize: 11, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.people_outline, size: 64, color: TrueLapColors.textMuted),
          const SizedBox(height: 16),
          const Text('No athletes found in organization repository', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 16)),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
            icon: const Icon(Icons.upload_file),
            label: const Text('Bulk Import CSV'),
            onPressed: () => _showBulkImportDialog(context),
          ),
        ],
      ),
    );
  }

  void _showAddParticipantDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final bibCtrl = TextEditingController();
    final teamCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();
    final seedCtrl = TextEditingController();
    String gender = 'M';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: TrueLapColors.darkSurface,
          title: const Text('Add Athlete to Central Registry'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Athlete Full Name')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: bibCtrl, decoration: const InputDecoration(labelText: 'Bib #'))),
                    const SizedBox(width: 12),
                    DropdownButton<String>(
                      value: gender,
                      items: const [
                        DropdownMenuItem(value: 'M', child: Text('Male')),
                        DropdownMenuItem(value: 'F', child: Text('Female')),
                        DropdownMenuItem(value: 'O', child: Text('Other')),
                      ],
                      onChanged: (val) {
                        if (val != null) setDialogState(() => gender = val);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: teamCtrl, decoration: const InputDecoration(labelText: 'Team / School House')),
                const SizedBox(height: 10),
                TextField(controller: categoryCtrl, decoration: const InputDecoration(labelText: 'Category (e.g. Boys U16)')),
                const SizedBox(height: 10),
                TextField(controller: seedCtrl, decoration: const InputDecoration(labelText: 'Seed Time in seconds (optional)'), keyboardType: TextInputType.number),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.emeraldVerified),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty || bibCtrl.text.trim().isEmpty) return;
                final newParticipant = Participant(
                  id: 'p_${widget.organizationId}_${bibCtrl.text.trim()}',
                  eventId: '',
                  organizationId: widget.organizationId,
                  name: nameCtrl.text.trim(),
                  bibNumber: bibCtrl.text.trim(),
                  gender: gender,
                  dob: '2008-01-01',
                  teamName: teamCtrl.text.trim().isEmpty ? 'Individual' : teamCtrl.text.trim(),
                  category: categoryCtrl.text.trim(),
                  seedTimeSeconds: double.tryParse(seedCtrl.text.trim()),
                );
                await widget.firestoreService.saveCentralParticipant(newParticipant);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('Save to Registry'),
            ),
          ],
        ),
      ),
    );
  }

  void _showBulkImportDialog(BuildContext context) {
    final csvCtrl = TextEditingController(
      text: 'Name,Bib,Gender,Team,Category,SeedTime\n'
          'Arjun Sharma,101,M,Red House,Boys U16,11.45\n'
          'Rahul Verma,102,M,Blue House,Boys U16,11.80\n'
          'Priya Sen,201,F,Green House,Girls U16,12.30\n'
          'Sneha Patel,202,F,Gold House,Girls U16,12.60',
    );

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        title: const Text('Bulk Import Athletes (CSV)'),
        content: SizedBox(
          width: 500,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Format: Name,Bib,Gender,Team,Category,SeedTime', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 13)),
              const SizedBox(height: 12),
              TextField(
                controller: csvCtrl,
                maxLines: 8,
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: TrueLapColors.darkCard,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
            onPressed: () async {
              final lines = csvCtrl.text.trim().split('\n');
              final List<Participant> parsedList = [];
              for (int i = 1; i < lines.length; i++) {
                final row = lines[i].split(',');
                if (row.length >= 4) {
                  final name = row[0].trim();
                  final bib = row[1].trim();
                  final gender = row[2].trim();
                  final team = row[3].trim();
                  final cat = row.length > 4 ? row[4].trim() : '';
                  final seed = row.length > 5 ? double.tryParse(row[5].trim()) : null;

                  parsedList.add(Participant(
                    id: 'p_${widget.organizationId}_$bib',
                    eventId: '',
                    organizationId: widget.organizationId,
                    name: name,
                    bibNumber: bib,
                    gender: gender,
                    dob: '2008-01-01',
                    teamName: team,
                    category: cat,
                    seedTimeSeconds: seed,
                  ));
                }
              }

              if (parsedList.isNotEmpty) {
                await widget.firestoreService.bulkImportParticipants(widget.organizationId, parsedList);
              }
              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
            },
            child: const Text('Import Athletes'),
          ),
        ],
      ),
    );
  }
}
