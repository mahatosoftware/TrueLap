import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:truelap/core/auth/tournament_rbac_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_rbac_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

class TournamentMembersScreen extends StatefulWidget {
  final Tournament tournament;
  final TournamentRbacService rbacService;
  final String currentUserId;

  const TournamentMembersScreen({
    super.key,
    required this.tournament,
    required this.rbacService,
    required this.currentUserId,
  });

  @override
  State<TournamentMembersScreen> createState() => _TournamentMembersScreenState();
}

class _TournamentMembersScreenState extends State<TournamentMembersScreen> {
  @override
  void initState() {
    super.initState();
    widget.rbacService.addListener(_onUpdate);
  }

  @override
  void dispose() {
    widget.rbacService.removeListener(_onUpdate);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  bool get _canManageMembers => widget.rbacService.hasPermission(
        widget.tournament.id,
        widget.currentUserId,
        TournamentPermissions.manageMembers,
      );

  bool get _isOwner =>
      widget.rbacService.resolveEffectiveRole(widget.tournament.id, widget.currentUserId) ==
      TournamentRole.owner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final members = widget.rbacService.listMembers(widget.tournament.id);
    final invitations = widget.rbacService.listInvitations(widget.tournament.id);
    final auditLogs = widget.rbacService.listAuditLogs(widget.tournament.id);

    final activeMembers = members.where((m) => m.isActive).toList();
    final ownersCount = activeMembers.where((m) => m.role == TournamentRole.owner).length;
    final adminsCount = activeMembers.where((m) => m.role == TournamentRole.administrator).length;
    final raceOpsCount = activeMembers
        .where((m) =>
            m.role == TournamentRole.raceManager ||
            m.role == TournamentRole.starterOperator ||
            m.role == TournamentRole.finishLineOperator)
        .length;
    final judgesCount = activeMembers.where((m) => m.role == TournamentRole.chiefJudge).length;
    final viewersCount = activeMembers.where((m) => m.role == TournamentRole.viewer).length;
    final pendingInvites = invitations.where((i) => i.status == TournamentInvitationStatus.pending).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Members & Permissions', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            Text(widget.tournament.name, style: const TextStyle(fontSize: 11, color: TrueLapColors.textMuted)),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('btn_members_show_qr'),
            icon: const Icon(Icons.qr_code_2, color: TrueLapColors.cyanAccent),
            tooltip: 'Tournament Join QR Code',
            onPressed: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text('Join ${widget.tournament.name}'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: QrImageView(
                          data: widget.tournament.joinQrPayload,
                          version: QrVersions.auto,
                          size: 180,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SelectableText('ID: ${widget.tournament.id}  •  PIN: ${widget.tournament.sessionPin}',
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
                  ],
                ),
              );
            },
          ),
          if (widget.rbacService.hasPermission(widget.tournament.id, widget.currentUserId, TournamentPermissions.viewAuditLog))
            IconButton(
              key: const Key('btn_view_audit_log'),
              icon: const Icon(Icons.history),
              tooltip: 'Audit Log (${auditLogs.length})',
              onPressed: () => _showAuditLogDialog(auditLogs),
            ),
          if (_canManageMembers)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ElevatedButton.icon(
                key: const Key('btn_add_member'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: TrueLapColors.emeraldVerified,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.person_add, size: 16),
                label: const Text('Add Member', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: _showAddMemberDialog,
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: !_canManageMembers && !widget.rbacService.hasPermission(widget.tournament.id, widget.currentUserId, TournamentPermissions.viewAuditLog)
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Access Restricted: Only the Tournament Owner and authorized Administrators can manage members.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: TrueLapColors.textMuted),
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _statChip('Total', '${activeMembers.length}', TrueLapColors.cyanAccent),
                      _statChip('Owners', '$ownersCount', TrueLapColors.amberWarning),
                      _statChip('Admins', '$adminsCount', TrueLapColors.electricBlue),
                      _statChip('Race Ops', '$raceOpsCount', TrueLapColors.emeraldVerified),
                      _statChip('Judges', '$judgesCount', Colors.purpleAccent),
                      _statChip('Viewers', '$viewersCount', TrueLapColors.textMuted),
                      _statChip('Pending', '${pendingInvites.length}', TrueLapColors.amberWarning),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Active & Suspended Members', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ...members.where((m) => m.membershipStatus != TournamentMembershipStatus.removed).map((m) {
                    return Card(
                      color: isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: m.role == TournamentRole.owner
                              ? TrueLapColors.amberWarning
                              : TrueLapColors.electricBlue.withValues(alpha: 0.25),
                          child: Text(
                            m.displayName.isNotEmpty ? m.displayName[0].toUpperCase() : '?',
                            style: TextStyle(
                              color: m.role == TournamentRole.owner ? Colors.black : theme.colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                m.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (m.role == TournamentRole.owner)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: TrueLapColors.amberWarning.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text('OWNER', style: TextStyle(color: TrueLapColors.amberWarning, fontSize: 10, fontWeight: FontWeight.bold)),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          '${m.email} • ${TournamentRoleMatrix.displayName(m.role)} • ${m.membershipStatus.name.toUpperCase()}',
                          style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                        ),
                        trailing: _canManageMembers && m.role != TournamentRole.owner
                            ? PopupMenuButton<String>(
                                onSelected: (act) => _handleMemberAction(act, m),
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'role', child: Text('Change Role / Permissions')),
                                  if (_isOwner)
                                    const PopupMenuItem(value: 'transfer', child: Text('Transfer Ownership')),
                                  const PopupMenuItem(value: 'suspend', child: Text('Suspend Member')),
                                  const PopupMenuItem(
                                    value: 'remove',
                                    child: Text('Remove Member', style: TextStyle(color: TrueLapColors.falseStartRed)),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  }),
                  if (invitations.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Invitations', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ...invitations.map((inv) => Card(
                          color: isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface,
                          child: ListTile(
                            leading: const Icon(Icons.mail_outline),
                            title: Text(inv.emailOrUserId, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              '${TournamentRoleMatrix.displayName(inv.assignedRole)} • ${inv.status.name.toUpperCase()} • Expires ${DateFormat('MMM d').format(inv.expiresAt)}',
                              style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                            ),
                            trailing: _canManageMembers && inv.status == TournamentInvitationStatus.pending
                                ? TextButton(
                                    onPressed: () => widget.rbacService.revokeInvitation(
                                      tournamentId: widget.tournament.id,
                                      actorUserId: widget.currentUserId,
                                      invitationId: inv.invitationId,
                                    ),
                                    child: const Text('Revoke', style: TextStyle(color: TrueLapColors.falseStartRed)),
                                  )
                                : null,
                          ),
                        )),
                  ],
                ],
              ),
            ),
      ),
    );
  }

  Widget _statChip(String label, String value, Color color) {
    return Chip(
      avatar: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.2),
        child: Text(value, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
      ),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  void _showAddMemberDialog() {
    final emailCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    var selectedRole = TournamentRole.raceManager;
    final customPerms = <String>{};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add / Invite Member'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('input_invite_email'),
                  controller: emailCtrl,
                  decoration: const InputDecoration(labelText: 'User Email or Username', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Display Name (for direct add)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<TournamentRole>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Role', border: OutlineInputBorder()),
                  items: TournamentRole.values
                      .where((r) => r != TournamentRole.owner)
                      .map((r) => DropdownMenuItem(value: r, child: Text(TournamentRoleMatrix.displayName(r))))
                      .toList(),
                  onChanged: (r) {
                    if (r != null) setDialogState(() => selectedRole = r);
                  },
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  dense: true,
                  title: const Text('Allow Approve Results (Custom)'),
                  value: customPerms.contains(TournamentPermissions.approveResults),
                  onChanged: (v) => setDialogState(() {
                    if (v == true) {
                      customPerms.add(TournamentPermissions.approveResults);
                    } else {
                      customPerms.remove(TournamentPermissions.approveResults);
                    }
                  }),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            OutlinedButton(
              onPressed: () {
                final email = emailCtrl.text.trim();
                if (email.isEmpty) return;
                try {
                  widget.rbacService.inviteMember(
                    tournamentId: widget.tournament.id,
                    actorUserId: widget.currentUserId,
                    emailOrUserId: email,
                    assignedRole: selectedRole,
                    customPermissions: customPerms,
                  );
                  Navigator.of(ctx).pop();
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                }
              },
              child: const Text('Send Invitation'),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_add_member'),
              onPressed: () {
                final email = emailCtrl.text.trim();
                if (email.isEmpty) return;
                try {
                  widget.rbacService.addMember(
                    tournamentId: widget.tournament.id,
                    actorUserId: widget.currentUserId,
                    targetUserId: email,
                    displayName: nameCtrl.text.trim().isEmpty ? email.split('@').first : nameCtrl.text.trim(),
                    email: email,
                    role: selectedRole,
                    customPermissions: customPerms,
                  );
                  Navigator.of(ctx).pop();
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                }
              },
              child: const Text('Add Directly'),
            ),
          ],
        ),
      ),
    );
  }

  void _handleMemberAction(String action, TournamentMembership member) {
    if (action == 'remove') {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Remove Member?'),
          content: Text('Revoke ${member.displayName}\'s access immediately? Audit history will be preserved.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.falseStartRed),
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.rbacService.removeMember(
                  tournamentId: widget.tournament.id,
                  actorUserId: widget.currentUserId,
                  targetUserId: member.userId,
                );
              },
              child: const Text('Remove'),
            ),
          ],
        ),
      );
    } else if (action == 'suspend') {
      widget.rbacService.suspendMember(
        tournamentId: widget.tournament.id,
        actorUserId: widget.currentUserId,
        targetUserId: member.userId,
      );
    } else if (action == 'transfer') {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm Ownership Transfer'),
          content: Text('Transfer primary Owner control of "${widget.tournament.name}" to ${member.displayName}? You will become an Administrator.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.amberWarning, foregroundColor: Colors.black),
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.rbacService.transferOwnership(
                  tournamentId: widget.tournament.id,
                  currentOwnerId: widget.currentUserId,
                  newOwnerId: member.userId,
                  explicitConfirmation: true,
                );
              },
              child: const Text('Confirm Transfer'),
            ),
          ],
        ),
      );
    } else if (action == 'role') {
      var role = member.role;
      showDialog(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            title: Text('Change Role: ${member.displayName}'),
            content: DropdownButtonFormField<TournamentRole>(
              initialValue: role,
              items: TournamentRole.values
                  .where((r) => r != TournamentRole.owner)
                  .map((r) => DropdownMenuItem(value: r, child: Text(TournamentRoleMatrix.displayName(r))))
                  .toList(),
              onChanged: (r) {
                if (r != null) setS(() => role = r);
              },
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  widget.rbacService.changeMemberRole(
                    tournamentId: widget.tournament.id,
                    actorUserId: widget.currentUserId,
                    targetUserId: member.userId,
                    newRole: role,
                  );
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
    }
  }

  void _showAuditLogDialog(List<TournamentAuditLog> logs) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tournament Audit Trail'),
        content: SizedBox(
          width: 420,
          height: 360,
          child: ListView.builder(
            itemCount: logs.length,
            itemBuilder: (_, i) {
              final log = logs[logs.length - 1 - i];
              return ListTile(
                dense: true,
                title: Text('${log.action} (${log.entityType})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                subtitle: Text('By ${log.userId} • ${log.newData ?? ''}', style: const TextStyle(fontSize: 11)),
                trailing: Text(DateFormat('HH:mm:ss').format(log.createdAt), style: const TextStyle(fontSize: 10)),
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
        ],
      ),
    );
  }
}
