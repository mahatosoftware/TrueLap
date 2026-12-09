import 'package:flutter/material.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Dedicated Race Officials management screen for a specific race,
/// plus a Bulk Assignment view for assigning officials across multiple races.
class RaceOfficialsScreen extends StatefulWidget {
  final Tournament tournament;
  final TournamentEvent raceEvent;
  final HierarchicalRbacService rbacService;
  final String currentUserId;

  const RaceOfficialsScreen({
    super.key,
    required this.tournament,
    required this.raceEvent,
    required this.rbacService,
    required this.currentUserId,
  });

  @override
  State<RaceOfficialsScreen> createState() => _RaceOfficialsScreenState();
}

class _RaceOfficialsScreenState extends State<RaceOfficialsScreen> {
  static const List<RaceRole> _operationalRoles = [
    RaceRole.starter,
    RaceRole.finishLineRecorder,
    RaceRole.lapRecorder,
    RaceRole.raceJudge,
    RaceRole.raceOperator,
  ];

  bool get _canAssign => widget.rbacService.evaluatePermission(
        userId: widget.currentUserId,
        organizationId: widget.tournament.orgId,
        tournamentId: widget.tournament.id,
        permission: HierarchicalPermissions.tournamentAssignOfficials,
      );

  Future<void> _openAssignDialog(
    RaceRole role, {
    RaceAssignment? replacing,
  }) async {
    final orgMembers = widget.rbacService.getOrgMembers(widget.tournament.orgId);
    final tMembers = widget.rbacService.getTournamentMembers(widget.tournament.id);

    // Combine eligible org & tournament members cleanly by userId
    final eligibleMap = <String, ({String userId, String name, String email})>{};
    for (final m in orgMembers) {
      eligibleMap[m.userId] = (userId: m.userId, name: m.displayName, email: m.email);
    }
    for (final m in tMembers) {
      eligibleMap[m.userId] = (userId: m.userId, name: m.displayName, email: m.email);
    }
    final eligible = eligibleMap.values.toList();

    final selectedIds = <String>{};
    var search = '';
    var availableOnly = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final filtered = eligible.where((m) {
            if (search.isNotEmpty &&
                !m.name.toLowerCase().contains(search.toLowerCase()) &&
                !m.email.toLowerCase().contains(search.toLowerCase())) {
              return false;
            }
            if (availableOnly) {
              final conflicts = widget.rbacService.detectSchedulingConflicts(
                userId: m.userId,
                targetRaceId: widget.raceEvent.id,
                targetScheduledStart: widget.raceEvent.scheduledTime,
              );
              if (conflicts.isNotEmpty) return false;
            }
            return true;
          }).toList();

          return AlertDialog(
            title: Text(
              replacing != null
                  ? 'Replace ${HierarchicalPermissions.raceRoleDisplayName(role)}'
                  : 'Assign ${HierarchicalPermissions.raceRoleDisplayName(role)}',
            ),
            content: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const Key('field_search_officials'),
                    decoration: const InputDecoration(
                      labelText: 'Search members by name or email',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => setDialogState(() => search = v),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available only (no schedule conflict)', style: TextStyle(fontSize: 13)),
                    value: availableOnly,
                    onChanged: (v) => setDialogState(() => availableOnly = v),
                  ),
                  const Divider(),
                  if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'No eligible members match your filter.',
                        style: TextStyle(color: TrueLapColors.textMuted),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final m = filtered[i];
                          final conflicts = widget.rbacService.detectSchedulingConflicts(
                            userId: m.userId,
                            targetRaceId: widget.raceEvent.id,
                            targetScheduledStart: widget.raceEvent.scheduledTime,
                          );
                          final isSelected = selectedIds.contains(m.userId);
                          return CheckboxListTile(
                            value: isSelected,
                            title: Text(m.name),
                            subtitle: conflicts.isNotEmpty
                                ? Text(
                                    'Conflict: ${conflicts.first.conflictingRaceName}',
                                    style: const TextStyle(color: Colors.amber, fontSize: 11),
                                  )
                                : Text(m.email, style: const TextStyle(fontSize: 11)),
                            secondary: CircleAvatar(
                              child: Text(m.name.isNotEmpty ? m.name[0].toUpperCase() : '?'),
                            ),
                            onChanged: (checked) {
                              setDialogState(() {
                                if (replacing != null) {
                                  selectedIds.clear();
                                  if (checked == true) selectedIds.add(m.userId);
                                } else {
                                  if (checked == true) {
                                    selectedIds.add(m.userId);
                                  } else {
                                    selectedIds.remove(m.userId);
                                  }
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                key: const Key('btn_confirm_assign_officials'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: TrueLapColors.emeraldVerified,
                  foregroundColor: Colors.black,
                ),
                onPressed: selectedIds.isEmpty
                    ? null
                    : () {
                        if (replacing != null) {
                          widget.rbacService.removeRaceOfficial(
                            assignmentId: replacing.id,
                            actorUserId: widget.currentUserId,
                          );
                        }
                        var conflictCount = 0;
                        for (final uid in selectedIds) {
                          final mem = eligibleMap[uid]!;
                          final res = widget.rbacService.assignRaceOfficial(
                            raceId: widget.raceEvent.id,
                            raceName: '${widget.raceEvent.categoryName} — ${widget.raceEvent.discipline}',
                            tournamentId: widget.tournament.id,
                            organizationId: widget.tournament.orgId,
                            actorUserId: widget.currentUserId,
                            targetUserId: mem.userId,
                            targetDisplayName: mem.name,
                            role: role,
                            scheduledStart: widget.raceEvent.scheduledTime,
                          );
                          conflictCount += res.conflicts.length;
                        }
                        Navigator.of(ctx).pop();
                        if (conflictCount > 0 && mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Assigned with $conflictCount scheduling conflict warning(s).',
                              ),
                            ),
                          );
                        }
                      },
                child: const Text('Confirm Assignment'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showHistoryDialog() {
    final logs = widget.rbacService.auditLogs
        .where((l) => l.raceId == widget.raceEvent.id)
        .toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Race Assignment History'),
        content: SizedBox(
          width: 420,
          child: logs.isEmpty
              ? const Text('No assignment history recorded yet.')
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: logs.length,
                    itemBuilder: (_, i) {
                      final l = logs[i];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.history, size: 18),
                        title: Text(l.action),
                        subtitle: Text('By ${l.performedBy} • ${l.newValue ?? l.oldValue ?? ''}'),
                      );
                    },
                  ),
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.rbacService,
      builder: (context, _) {
        final assignments = widget.rbacService.getAssignmentsForRace(widget.raceEvent.id);
        final readiness = widget.rbacService.evaluateRaceReadiness(
          raceId: widget.raceEvent.id,
          isLapBasedRace: widget.raceEvent.distanceMeters > 400,
        );

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Race Officials', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                Text(
                  '${widget.raceEvent.categoryName} — ${widget.raceEvent.discipline}',
                  style: const TextStyle(fontSize: 12, color: TrueLapColors.textMuted),
                ),
              ],
            ),
            actions: [
              IconButton(
                key: const Key('btn_race_assignment_history'),
                icon: const Icon(Icons.history),
                tooltip: 'Assignment History',
                onPressed: _showHistoryDialog,
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Readiness Status Banner
                Card(
                  color: readiness.isReady
                      ? TrueLapColors.emeraldVerified.withValues(alpha: 0.14)
                      : Colors.amber.withValues(alpha: 0.14),
                  child: ListTile(
                    leading: Icon(
                      readiness.isReady ? Icons.verified_user : Icons.warning_amber_rounded,
                      color: readiness.isReady ? TrueLapColors.emeraldVerified : Colors.amber,
                    ),
                    title: Text(
                      readiness.isReady
                          ? 'Race Officials Ready'
                          : 'Readiness: ${readiness.state.name}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: readiness.missingRequiredRoles.isNotEmpty
                        ? Text(
                            'Missing: ${readiness.missingRequiredRoles.map(HierarchicalPermissions.raceRoleDisplayName).join(', ')}',
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                ..._operationalRoles.map((role) {
                  final roleAssignments =
                      assignments.where((a) => a.role == role).toList();
                  final roleName = HierarchicalPermissions.raceRoleDisplayName(role);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  roleName,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                              ),
                              if (_canAssign)
                                OutlinedButton.icon(
                                  key: Key('btn_assign_${role.name}'),
                                  icon: const Icon(Icons.person_add, size: 16),
                                  label: Text(roleAssignments.isEmpty ? 'Assign' : 'Add'),
                                  onPressed: () => _openAssignDialog(role),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (roleAssignments.isEmpty)
                            Text(
                              'No $roleName assigned',
                              style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                            )
                          else
                            ...roleAssignments.map((a) {
                              final conflicts = widget.rbacService.detectSchedulingConflicts(
                                userId: a.userId,
                                targetRaceId: widget.raceEvent.id,
                                targetScheduledStart: a.scheduledStart,
                              );
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: CircleAvatar(
                                  child: Text(
                                    a.displayName.isNotEmpty ? a.displayName[0].toUpperCase() : '?',
                                  ),
                                ),
                                title: Text(a.displayName),
                                subtitle: Text(
                                  conflicts.isNotEmpty
                                      ? '$roleName • Conflict: ${conflicts.first.conflictingRaceName}'
                                      : '$roleName • Active',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: conflicts.isNotEmpty
                                        ? Colors.amber
                                        : TrueLapColors.emeraldVerified,
                                  ),
                                ),
                                trailing: _canAssign
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Replace Official',
                                            icon: const Icon(Icons.swap_horiz, size: 18),
                                            onPressed: () => _openAssignDialog(role, replacing: a),
                                          ),
                                          IconButton(
                                            tooltip: 'Remove Official',
                                            icon: const Icon(Icons.close, size: 18, color: TrueLapColors.falseStartRed),
                                            onPressed: () => widget.rbacService.removeRaceOfficial(
                                              assignmentId: a.id,
                                              actorUserId: widget.currentUserId,
                                            ),
                                          ),
                                        ],
                                      )
                                    : null,
                              );
                            }),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Bulk Race Officials Assignment Screen for assigning officials across multiple races at once.
class BulkRaceOfficialsScreen extends StatefulWidget {
  final Tournament tournament;
  final HierarchicalRbacService rbacService;
  final String currentUserId;

  const BulkRaceOfficialsScreen({
    super.key,
    required this.tournament,
    required this.rbacService,
    required this.currentUserId,
  });

  @override
  State<BulkRaceOfficialsScreen> createState() =>
      _BulkRaceOfficialsScreenState();
}

class _BulkRaceOfficialsScreenState extends State<BulkRaceOfficialsScreen> {
  final Set<String> _selectedRaceIds = {};
  final Set<String> _selectedUserIds = {};
  RaceRole _selectedRole = RaceRole.starter;

  @override
  Widget build(BuildContext context) {
    final orgMembers = widget.rbacService.getOrgMembers(widget.tournament.orgId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bulk Assign Race Officials'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            DropdownButtonFormField<RaceRole>(
              key: const Key('dropdown_bulk_race_role'),
              initialValue: _selectedRole,
              decoration: const InputDecoration(
                labelText: 'Race Role to Assign',
                border: OutlineInputBorder(),
              ),
              items: RaceRole.values
                  .map(
                    (r) => DropdownMenuItem(
                      value: r,
                      child: Text(HierarchicalPermissions.raceRoleDisplayName(r)),
                    ),
                  )
                  .toList(),
              onChanged: (r) {
                if (r != null) setState(() => _selectedRole = r);
              },
            ),
            const SizedBox(height: 16),
            const Text('1. Select Races', style: TextStyle(fontWeight: FontWeight.bold)),
            ...widget.tournament.events.map(
              (ev) => CheckboxListTile(
                value: _selectedRaceIds.contains(ev.id),
                title: Text('${ev.categoryName} — ${ev.discipline}'),
                onChanged: (val) => setState(() {
                  if (val == true) {
                    _selectedRaceIds.add(ev.id);
                  } else {
                    _selectedRaceIds.remove(ev.id);
                  }
                }),
              ),
            ),
            const Divider(),
            const Text('2. Select Officials', style: TextStyle(fontWeight: FontWeight.bold)),
            ...orgMembers.map(
              (m) => CheckboxListTile(
                value: _selectedUserIds.contains(m.userId),
                title: Text(m.displayName),
                subtitle: Text(m.email),
                onChanged: (val) => setState(() {
                  if (val == true) {
                    _selectedUserIds.add(m.userId);
                  } else {
                    _selectedUserIds.remove(m.userId);
                  }
                }),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              key: const Key('btn_confirm_bulk_assign'),
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.check),
              label: const Text('Assign Across Selected Races', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: _selectedRaceIds.isEmpty || _selectedUserIds.isEmpty
                  ? null
                  : () {
                      final races = widget.tournament.events
                          .where((e) => _selectedRaceIds.contains(e.id))
                          .map((e) => (
                                raceId: e.id,
                                raceName: '${e.categoryName} — ${e.discipline}',
                                scheduledStart: e.scheduledTime,
                              ))
                          .toList();
                      final officials = orgMembers
                          .where((m) => _selectedUserIds.contains(m.userId))
                          .map((m) => (
                                userId: m.userId,
                                displayName: m.displayName,
                                avatarUrl: m.avatarUrl,
                              ))
                          .toList();

                      widget.rbacService.bulkAssignRaceOfficials(
                        races: races,
                        tournamentId: widget.tournament.id,
                        organizationId: widget.tournament.orgId,
                        actorUserId: widget.currentUserId,
                        officials: officials,
                        role: _selectedRole,
                      );
                      Navigator.of(context).pop();
                    },
            ),
          ],
        ),
      ),
    );
  }
}
