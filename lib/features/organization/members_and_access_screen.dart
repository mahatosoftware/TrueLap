import 'package:flutter/material.dart';
import 'package:truelap/core/auth/auth_models.dart';
import 'package:truelap/core/auth/membership_repository.dart';
import 'package:truelap/core/auth/permission_registry.dart';
import 'package:truelap/core/theme/app_theme.dart';

class MembersAndAccessScreen extends StatefulWidget {
  final String organizationId;
  final String organizationName;
  final String currentUserId;
  final MembershipRepository membershipRepository;

  const MembersAndAccessScreen({
    super.key,
    required this.organizationId,
    required this.organizationName,
    required this.currentUserId,
    required this.membershipRepository,
  });

  @override
  State<MembersAndAccessScreen> createState() => _MembersAndAccessScreenState();
}

class _MembersAndAccessScreenState extends State<MembersAndAccessScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final List<OrganizationMembership> _members = [];
  final List<UserInvitation> _invitations = [];
  final List<CustomRole> _customRoles = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  void _loadData() {
    // Populate sample active members for immediate interaction
    _members.clear();
    _members.addAll([
      OrganizationMembership(
        userId: widget.currentUserId,
        organizationId: widget.organizationId,
        roleIds: const ['ORGANIZATION_OWNER'],
        joinedAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
      OrganizationMembership(
        userId: 'usr_admin_02',
        organizationId: widget.organizationId,
        roleIds: const ['ORGANIZATION_ADMINISTRATOR'],
        joinedAt: DateTime(2026, 2, 10),
        updatedAt: DateTime(2026, 2, 10),
      ),
      OrganizationMembership(
        userId: 'usr_judge_01',
        organizationId: widget.organizationId,
        roleIds: const ['CHIEF_JUDGE'],
        joinedAt: DateTime(2026, 3, 1),
        updatedAt: DateTime(2026, 3, 1),
      ),
    ]);

    _customRoles.clear();
    _customRoles.addAll([
      CustomRole(
        roleId: 'role_finish_reviewer',
        organizationId: widget.organizationId,
        roleName: 'Finish-Line Reviewer',
        description: 'Assists judge with photo-finish alignment without final approval rights',
        permissionIds: const {
          TrueLapPermissions.eventRead,
          TrueLapPermissions.evidenceRead,
          TrueLapPermissions.evidenceAnnotate,
          TrueLapPermissions.judgeReview,
        },
        createdBy: widget.currentUserId,
        createdAt: DateTime(2026, 2, 15),
        updatedAt: DateTime(2026, 2, 15),
      ),
    ]);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      appBar: AppBar(
        title: Text('${widget.organizationName} — Access Control'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: TrueLapColors.cyanAccent,
          tabs: const [
            Tab(icon: Icon(Icons.people), text: 'Members'),
            Tab(icon: Icon(Icons.mail_outline), text: 'Invitations'),
            Tab(icon: Icon(Icons.admin_panel_settings), text: 'Custom Roles'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Invite Member',
            icon: const Icon(Icons.person_add_alt_1, color: TrueLapColors.emeraldVerified),
            onPressed: () => _showInviteMemberDialog(context),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildMembersTab(),
            _buildInvitationsTab(),
            _buildCustomRolesTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildMembersTab() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _members.length,
      separatorBuilder: (_, _) => const Divider(color: TrueLapColors.cardBorder, height: 1),
      itemBuilder: (context, index) {
        final member = _members[index];
        final isOwner = member.roleIds.contains('ORGANIZATION_OWNER');

        return Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          color: index.isEven ? TrueLapColors.darkSurface.withValues(alpha: 0.5) : Colors.transparent,
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: isOwner ? TrueLapColors.goldMedal.withValues(alpha: 0.2) : TrueLapColors.electricBlue.withValues(alpha: 0.2),
                child: Icon(
                  isOwner ? Icons.workspace_premium : Icons.person,
                  color: isOwner ? TrueLapColors.goldMedal : TrueLapColors.electricBlue,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'User ${member.userId}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: member.roleIds.map((r) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: TrueLapColors.darkCard,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: TrueLapColors.cardBorder),
                          ),
                          child: Text(
                            r.replaceAll('_', ' '),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: TrueLapColors.cyanAccent),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: TrueLapColors.emeraldVerified.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  member.membershipStatus.name.toUpperCase(),
                  style: const TextStyle(color: TrueLapColors.emeraldVerified, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInvitationsTab() {
    if (_invitations.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.mark_email_read_outlined, size: 64, color: TrueLapColors.textMuted),
            const SizedBox(height: 16),
            const Text('No pending invitations', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 16)),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
              icon: const Icon(Icons.send),
              label: const Text('Send an Invite'),
              onPressed: () => _showInviteMemberDialog(context),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _invitations.length,
      separatorBuilder: (_, _) => const Divider(color: TrueLapColors.cardBorder, height: 1),
      itemBuilder: (context, index) {
        final inv = _invitations[index];
        return ListTile(
          leading: const Icon(Icons.mail, color: TrueLapColors.cyanAccent),
          title: Text(inv.invitedUserEmail, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('Roles: ${inv.roleIds.join(', ')} • Expires: ${inv.expiresAt.toString().substring(0, 10)}'),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.amber),
            ),
            child: Text(inv.invitationStatus.name.toUpperCase(), style: const TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        );
      },
    );
  }

  Widget _buildCustomRolesTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: TrueLapColors.darkSurface,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ORGANIZATION CUSTOM ROLES', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: TrueLapColors.textMuted)),
                  SizedBox(height: 4),
                  Text('Author roles with bounded delegation limits', style: TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
                icon: const Icon(Icons.add_moderator),
                label: const Text('New Role'),
                onPressed: () => _showCreateCustomRoleDialog(context),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _customRoles.length,
            separatorBuilder: (_, _) => const Divider(color: TrueLapColors.cardBorder, height: 1),
            itemBuilder: (context, index) {
              final role = _customRoles[index];
              return Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: TrueLapColors.darkCard,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: TrueLapColors.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(role.roleName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: TrueLapColors.electricBlue.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(role.scope, style: const TextStyle(color: TrueLapColors.electricBlue, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(role.description, style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 13)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: role.permissionIds.map((p) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF334155)),
                          ),
                          child: Text(p, style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: TrueLapColors.emeraldVerified)),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showInviteMemberDialog(BuildContext context) {
    final emailCtrl = TextEditingController();
    String selectedRole = 'JUDGE';
    final List<String> availableRoles = [
      'ORGANIZATION_ADMINISTRATOR',
      'EVENT_ORGANIZER',
      'RACE_MANAGER',
      'CHIEF_JUDGE',
      'JUDGE',
      'TIMING_OPERATOR',
      'STARTER',
      'CAMERA_OPERATOR',
      'DISPLAY_OPERATOR',
      'EVENT_VIEWER',
    ];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: TrueLapColors.darkSurface,
          title: const Text('Invite Member to Organization / Event'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email Address', border: OutlineInputBorder()),
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Assigned Role', border: OutlineInputBorder()),
                  items: availableRoles.map((r) => DropdownMenuItem(value: r, child: Text(r.replaceAll('_', ' ')))).toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedRole = val);
                  },
                ),
                const SizedBox(height: 16),
                const Text('Resource Scoping (Optional):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: TrueLapColors.textMuted)),
                const SizedBox(height: 4),
                const Text('By default, official role applies to all races in this event.', style: TextStyle(fontSize: 12, color: TrueLapColors.textMuted)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
              onPressed: () async {
                final email = emailCtrl.text.trim();
                if (email.isEmpty) return;

                final newInvitation = UserInvitation(
                  invitationId: 'inv_${DateTime.now().millisecondsSinceEpoch}',
                  organizationId: widget.organizationId,
                  invitedUserEmail: email,
                  invitedBy: widget.currentUserId,
                  roleIds: [selectedRole],
                  secureTokenHash: 'token_hash_${DateTime.now().millisecondsSinceEpoch}',
                  expiresAt: DateTime.now().add(const Duration(days: 7)),
                  createdAt: DateTime.now(),
                );

                await widget.membershipRepository.createInvitation(newInvitation);
                setState(() => _invitations.add(newInvitation));

                if (dialogCtx.mounted) {
                  Navigator.pop(dialogCtx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: TrueLapColors.emeraldVerified,
                      content: Text('Invitation sent to $email as ${selectedRole.replaceAll('_', ' ')}'),
                    ),
                  );
                }
              },
              child: const Text('Send Invitation'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateCustomRoleDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final Set<String> selectedPermissions = {
      TrueLapPermissions.eventRead,
      TrueLapPermissions.raceRead,
      TrueLapPermissions.heatRead,
    };

    final List<String> permissionsPool = [
      TrueLapPermissions.eventRead,
      TrueLapPermissions.eventUpdate,
      TrueLapPermissions.participantRead,
      TrueLapPermissions.raceRead,
      TrueLapPermissions.heatRead,
      TrueLapPermissions.heatGenerate,
      TrueLapPermissions.timingRead,
      TrueLapPermissions.cameraRead,
      TrueLapPermissions.evidenceRead,
      TrueLapPermissions.evidenceAnnotate,
      TrueLapPermissions.judgeReview,
      TrueLapPermissions.judgeApprove,
      TrueLapPermissions.displayRead,
      TrueLapPermissions.displayControl,
    ];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: TrueLapColors.darkSurface,
          title: const Text('Author Custom Role'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Role Name (e.g. Assistant Timer)')),
                  const SizedBox(height: 10),
                  TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
                  const SizedBox(height: 16),
                  const Text('Select Permitted Capabilities:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: TrueLapColors.cyanAccent)),
                  const SizedBox(height: 8),
                  ...permissionsPool.map((p) {
                    final isChecked = selectedPermissions.contains(p);
                    return CheckboxListTile(
                      dense: true,
                      title: Text(p, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                      value: isChecked,
                      activeColor: TrueLapColors.cyanAccent,
                      checkColor: Colors.black,
                      onChanged: (val) {
                        setDialogState(() {
                          if (val == true) {
                            selectedPermissions.add(p);
                          } else {
                            selectedPermissions.remove(p);
                          }
                        });
                      },
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;

                final newRole = CustomRole(
                  roleId: 'role_${DateTime.now().millisecondsSinceEpoch}',
                  organizationId: widget.organizationId,
                  roleName: nameCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  permissionIds: selectedPermissions,
                  createdBy: widget.currentUserId,
                  createdAt: DateTime.now(),
                  updatedAt: DateTime.now(),
                );

                await widget.membershipRepository.saveCustomRole(newRole);
                setState(() => _customRoles.add(newRole));

                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              },
              child: const Text('Save Custom Role'),
            ),
          ],
        ),
      ),
    );
  }
}
