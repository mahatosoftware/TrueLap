import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:truelap/core/auth/auth_models.dart';
import 'package:truelap/core/auth/membership_repository.dart';
import 'package:truelap/core/auth/permission_registry.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/organization_group_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

class MembersAndAccessScreen extends StatefulWidget {
  final String organizationId;
  final String organizationName;
  final String currentUserId;
  final MembershipRepository membershipRepository;
  final Organization? organization;
  final OrganizationGroupService? groupService;
  final Stream<Organization?>? organizationStream;
  final ValueChanged<Organization>? onOrganizationUpdated;

  const MembersAndAccessScreen({
    super.key,
    required this.organizationId,
    required this.organizationName,
    required this.currentUserId,
    required this.membershipRepository,
    this.organization,
    this.groupService,
    this.organizationStream,
    this.onOrganizationUpdated,
  });

  @override
  State<MembersAndAccessScreen> createState() => _MembersAndAccessScreenState();
}

class _MembersAndAccessScreenState extends State<MembersAndAccessScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Organization? _org;
  late final OrganizationGroupService _groupService;
  StreamSubscription<Organization?>? _orgSub;
  StreamSubscription<List<OrganizationJoinRequest>>? _joinRequestsSub;
  StreamSubscription<List<OrganizationMember>>? _orgMembersSub;

  final List<OrganizationMembership> _members = [];
  final Map<String, String> _memberNames = {};
  final Map<String, String> _memberEmails = {};
  final Set<String> _fetchedUserIds = {};
  final List<OrganizationJoinRequest> _joinRequests = [];
  final List<UserInvitation> _invitations = [];
  final List<CustomRole> _customRoles = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _org = widget.organization;
    _groupService = widget.groupService ?? OrganizationGroupService();
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null && currentUser.uid == widget.currentUserId) {
        if ((currentUser.displayName ?? '').trim().isNotEmpty) {
          _memberNames[currentUser.uid] = currentUser.displayName!.trim();
        }
        if ((currentUser.email ?? '').trim().isNotEmpty) {
          _memberEmails[currentUser.uid] = currentUser.email!.trim();
        }
      }
    } catch (_) {}
    _orgSub = widget.organizationStream?.listen((remoteOrg) {
      if (!mounted || remoteOrg == null) return;
      setState(() {
        _org = remoteOrg;
        _syncOrgMembers();
      });
    });
    _joinRequestsSub = _groupService
        .streamOrgJoinRequests(widget.organizationId)
        .listen((requests) {
      if (!mounted) return;
      setState(() {
        _joinRequests
          ..clear()
          ..addAll(requests);
        for (final req in requests) {
          if (req.applicantName.trim().isNotEmpty) {
            _memberNames[req.userId] = req.applicantName.trim();
          }
          if (req.applicantEmail.trim().isNotEmpty) {
            _memberEmails[req.userId] = req.applicantEmail.trim();
          }
        }
      });
    });
    _orgMembersSub = FirestoreService()
        .streamOrganizationMembers(widget.organizationId)
        .listen((remoteMembers) {
      if (!mounted) return;
      setState(() {
        for (final rm in remoteMembers) {
          if (rm.displayName.trim().isNotEmpty) {
            _memberNames[rm.userId] = rm.displayName.trim();
          }
          if (rm.email.trim().isNotEmpty) {
            _memberEmails[rm.userId] = rm.email.trim();
          }
          if (!_members.any((m) => m.userId == rm.userId)) {
            _members.add(
              OrganizationMembership(
                userId: rm.userId,
                organizationId: widget.organizationId,
                roleIds: rm.roles.map((r) => r.name.toUpperCase()).toList(),
                joinedAt: rm.grantedAt,
                updatedAt: DateTime.now(),
              ),
            );
          }
        }
      });
      _fetchMissingMemberNames();
    });
    _loadData();
    _refreshOrganization();
  }

  Future<void> _fetchMissingMemberNames() async {
    for (final m in _members) {
      if (_memberNames.containsKey(m.userId) || _fetchedUserIds.contains(m.userId)) {
        continue;
      }
      _fetchedUserIds.add(m.userId);
      try {
        final profile = await FirestoreService().getUserContext(m.userId);
        if (!mounted || profile == null) continue;
        final name = (profile['displayName'] as String?)?.trim() ??
            (profile['name'] as String?)?.trim() ??
            '';
        final email = (profile['email'] as String?)?.trim() ?? '';
        if (name.isNotEmpty || email.isNotEmpty) {
          setState(() {
            if (name.isNotEmpty) _memberNames[m.userId] = name;
            if (email.isNotEmpty) _memberEmails[m.userId] = email;
          });
        }
      } catch (_) {}
    }
  }

  String _resolveMemberDisplayName(String userId) {
    final name = _memberNames[userId]?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final email = _memberEmails[userId]?.trim() ?? '';
    if (email.isNotEmpty) return email;
    return 'User $userId';
  }

  Future<void> _refreshOrganization() async {
    if (widget.organizationId.isEmpty) return;
    try {
      final latest = await FirestoreService().getOrganization(widget.organizationId);
      if (!mounted || latest == null) return;
      setState(() {
        _org = latest;
        _syncOrgMembers();
      });
      widget.onOrganizationUpdated?.call(latest);
    } catch (_) {}
  }

  void _loadData() {
    _members.clear();
    _customRoles.clear();
    if (widget.organization == null) {
      // Standalone/demo preview fallback when no persisted organization is provided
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
    _syncOrgMembers();
    _fetchMissingMemberNames();
  }

  void _syncOrgMembers() {
    final org = _org;
    if (org == null) return;
    final allUids = <String>{
      if (org.createdBy.trim().isNotEmpty) org.createdBy.trim(),
      ...org.adminIds.where((id) => id.trim().isNotEmpty),
      ...org.memberIds.where((id) => id.trim().isNotEmpty),
    };
    for (final uid in allUids) {
      if (_members.any((m) => m.userId == uid)) continue;
      final isAdmin = org.adminIds.contains(uid);
      final isOwner = org.createdBy == uid;
      _members.add(
        OrganizationMembership(
          userId: uid,
          organizationId: widget.organizationId,
          roleIds: [
            if (isOwner)
              'ORGANIZATION_OWNER'
            else if (isAdmin)
              'ORGANIZATION_ADMINISTRATOR'
            else
              'MEMBER',
          ],
          joinedAt: org.createdAt,
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  @override
  void dispose() {
    _orgSub?.cancel();
    _joinRequestsSub?.cancel();
    _orgMembersSub?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? TrueLapColors.darkBackground : TrueLapColors.lightBackground,
      appBar: AppBar(
        title: Text('${widget.organizationName} — Access Control'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: TrueLapColors.violetPrimary,
          labelColor: isDark ? Colors.white : TrueLapColors.violetPrimary,
          tabs: const [
            Tab(icon: Icon(Icons.people), text: 'Members'),
            Tab(icon: Icon(Icons.mail_outline), text: 'Invitations'),
            Tab(icon: Icon(Icons.admin_panel_settings), text: 'Custom Roles'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Requests & Members',
            icon: const Icon(Icons.refresh, color: TrueLapColors.violetPrimary),
            onPressed: _refreshOrganization,
          ),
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

  Future<void> _handlePendingDecision(
    String pendingUid, {
    required bool approve,
    OrganizationJoinRequest? request,
  }) async {
    final org = _org;
    if (org == null) return;
    try {
      late final Organization updated;
      if (request != null) {
        final res = approve
            ? await _groupService.approveJoinRequest(
                organization: org,
                request: request,
                reviewerUserId: widget.currentUserId,
              )
            : await _groupService.rejectJoinRequest(
                organization: org,
                request: request,
                reviewerUserId: widget.currentUserId,
              );
        updated = res.organization;
      } else {
        updated = approve
            ? await _groupService.approvePendingMember(
                org,
                pendingUid,
                reviewerUserId: widget.currentUserId,
              )
            : await _groupService.rejectPendingMember(
                org,
                pendingUid,
                reviewerUserId: widget.currentUserId,
              );
      }
      if (!mounted) return;
      setState(() {
        _org = updated;
        if (request != null) {
          final idx = _joinRequests.indexWhere((r) => r.id == request.id);
          if (idx >= 0) {
            _joinRequests[idx] = request.copyWith(
              status: approve
                  ? JoinRequestStatus.approved
                  : JoinRequestStatus.rejected,
            );
          }
        }
        _syncOrgMembers();
      });
      widget.onOrganizationUpdated?.call(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Approved join request for ${request?.applicantName.isNotEmpty == true ? request!.applicantName : pendingUid}.'
                : 'Rejected join request for ${request?.applicantName.isNotEmpty == true ? request!.applicantName : pendingUid}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update join request: $e'),
          backgroundColor: TrueLapColors.falseStartRed,
        ),
      );
    }
  }

  Widget _buildMembersTab() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? TrueLapColors.darkSurface : Colors.white;
    final textColor = isDark ? Colors.white : TrueLapColors.slateText;
    final pendingRequests =
        _joinRequests.where((r) => r.isPending).toList();
    final pendingRequestUids = pendingRequests.map((r) => r.userId).toSet();
    final legacyPendingUids = (_org?.pendingMemberIds ?? const <String>[])
        .where((uid) => !pendingRequestUids.contains(uid))
        .toList();
    final totalPending = pendingRequests.length + legacyPendingUids.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showInviteMemberDialog(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Invite Member'),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: totalPending > 0
                ? TrueLapColors.amberWarning.withValues(alpha: 0.12)
                : cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: totalPending > 0
                  ? TrueLapColors.amberWarning.withValues(alpha: 0.6)
                  : (isDark ? TrueLapColors.cardBorder : TrueLapColors.lightCardBorder),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.pending_actions,
                    color: totalPending > 0 ? TrueLapColors.amberWarning : TrueLapColors.slateMuted,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Pending Join Requests ($totalPending)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: textColor,
                    ),
                  ),
                ],
              ),
              if (totalPending == 0)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'No pending join requests right now.',
                    style: TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                  ),
                )
              else ...[
                const SizedBox(height: 8),
                ...pendingRequests.map((req) {
                  final displayName = req.applicantName.trim().isNotEmpty
                      ? req.applicantName.trim()
                      : (req.applicantEmail.trim().isNotEmpty
                          ? req.applicantEmail.trim().split('@').first
                          : req.userId);
                  final initial = displayName.isNotEmpty
                      ? displayName[0].toUpperCase()
                      : '?';
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor:
                              TrueLapColors.cyanAccent.withValues(alpha: 0.2),
                          backgroundImage: (req.applicantPhotoUrl != null &&
                                  req.applicantPhotoUrl!.isNotEmpty)
                              ? NetworkImage(req.applicantPhotoUrl!)
                              : null,
                          child: (req.applicantPhotoUrl == null ||
                                  req.applicantPhotoUrl!.isEmpty)
                              ? Text(
                                  initial,
                                  style: const TextStyle(
                                    color: TrueLapColors.cyanAccent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                displayName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: textColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (req.applicantEmail.isNotEmpty)
                                Text(
                                  req.applicantEmail,
                                  style: const TextStyle(
                                    color: TrueLapColors.textMuted,
                                    fontSize: 11,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          key: Key('btn_reject_pending_${req.userId}'),
                          onPressed: () => _handlePendingDecision(
                            req.userId,
                            approve: false,
                            request: req,
                          ),
                          child: const Text('Reject',
                              style:
                                  TextStyle(color: TrueLapColors.falseStartRed)),
                        ),
                        const SizedBox(width: 4),
                        ElevatedButton(
                          key: Key('btn_approve_pending_${req.userId}'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.emeraldVerified,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                          ),
                          onPressed: () => _handlePendingDecision(
                            req.userId,
                            approve: true,
                            request: req,
                          ),
                          child: const Text('Approve'),
                        ),
                      ],
                    ),
                  );
                }),
                ...legacyPendingUids.map(
                  (pendingUid) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            pendingUid,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: textColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          key: Key('btn_reject_pending_$pendingUid'),
                          onPressed: () => _handlePendingDecision(pendingUid, approve: false),
                          child: const Text('Reject', style: TextStyle(color: TrueLapColors.falseStartRed)),
                        ),
                        const SizedBox(width: 4),
                        ElevatedButton(
                          key: Key('btn_approve_pending_$pendingUid'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.emeraldVerified,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          ),
                          onPressed: () => _handlePendingDecision(pendingUid, approve: true),
                          child: const Text('Approve'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: Builder(
            builder: (context) {
              final theme = Theme.of(context);
              final isDark = theme.brightness == Brightness.dark;
              final onSurface = theme.colorScheme.onSurface;
              final rowAltBg = isDark
                  ? TrueLapColors.darkSurface.withValues(alpha: 0.5)
                  : theme.colorScheme.surfaceContainerLow;
              final chipBg = isDark
                  ? TrueLapColors.darkCard
                  : theme.colorScheme.surfaceContainerHighest;
              final chipBorder = isDark
                  ? TrueLapColors.cardBorder
                  : theme.dividerColor;
              final chipText = isDark
                  ? TrueLapColors.cyanAccent
                  : TrueLapColors.electricBlue;

              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _members.length,
                separatorBuilder: (_, _) => Divider(color: chipBorder, height: 1),
                itemBuilder: (context, index) {
                  final member = _members[index];
                  final isOwner = member.roleIds.contains('ORGANIZATION_OWNER');

                  return Container(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    color: index.isEven ? rowAltBg : Colors.transparent,
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: isOwner
                              ? TrueLapColors.goldMedal.withValues(alpha: 0.2)
                              : TrueLapColors.electricBlue.withValues(alpha: 0.16),
                          child: Icon(
                            isOwner ? Icons.workspace_premium : Icons.person,
                            color: isOwner
                                ? TrueLapColors.goldMedal
                                : TrueLapColors.electricBlue,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _resolveMemberDisplayName(member.userId),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: onSurface,
                                ),
                              ),
                              if (_memberEmails[member.userId]?.isNotEmpty == true &&
                                  _memberNames[member.userId]?.isNotEmpty == true)
                                Text(
                                  _memberEmails[member.userId]!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: member.roleIds.map((r) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: chipBg,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: chipBorder),
                                    ),
                                    child: Text(
                                      r.replaceAll('_', ' '),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: chipText,
                                      ),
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
            },
          ),
        ),
      ],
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
