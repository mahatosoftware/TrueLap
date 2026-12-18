import 'dart:async';

import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/organization_group_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/organization/join_organization_qr_dialog.dart';

/// Modern Organization Discovery & Join Request screen.
/// Supports searching by name, entering a unique organization code, scanning a QR code,
/// submitting membership approval requests, and viewing pending/past requests.
class JoinOrganizationScreen extends StatefulWidget {
  final String currentUserId;
  final String currentUserName;
  final String currentUserEmail;
  final String? currentUserPhotoUrl;
  final List<Organization> knownOrganizations;
  final List<OrganizationJoinRequest> userJoinRequests;
  final OrganizationGroupService? groupService;
  final FirestoreService? firestoreService;
  final Future<void> Function(Organization org) onOpenOrganization;
  final Future<void> Function(Organization org) onCreateOrganization;
  final Future<bool> Function(String rawPayloadOrCode)? onJoinByCodeOrQr;
  final VoidCallback? onSignOut;
  final String? noticeMessage;

  const JoinOrganizationScreen({
    super.key,
    required this.currentUserId,
    this.currentUserName = '',
    this.currentUserEmail = '',
    this.currentUserPhotoUrl,
    this.knownOrganizations = const [],
    this.userJoinRequests = const [],
    this.groupService,
    this.firestoreService,
    required this.onOpenOrganization,
    required this.onCreateOrganization,
    this.onJoinByCodeOrQr,
    this.onSignOut,
    this.noticeMessage,
  });

  @override
  State<JoinOrganizationScreen> createState() => _JoinOrganizationScreenState();
}

class _JoinOrganizationScreenState extends State<JoinOrganizationScreen> {
  late final OrganizationGroupService _groupService;
  late final FirestoreService _firestoreService;

  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();

  Timer? _searchDebounce;
  String _searchQuery = '';
  List<Organization> _discoveredOrgs = [];
  bool _isSearching = false;
  String? _searchError;
  String? _actionStatusMessage;
  bool _isSubmittingAction = false;
  int _selectedModeIndex = 0; // 0 = Search, 1 = Code, 2 = QR
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _codeFocus = FocusNode();
  final Set<String> _pendingOrgIdsLocal = {};

  @override
  void initState() {
    super.initState();
    _groupService = widget.groupService ?? OrganizationGroupService();
    _firestoreService = widget.firestoreService ?? FirestoreService();
    _loadInitialOrganizations();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _codeCtrl.dispose();
    _searchFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  Future<void> _loadInitialOrganizations() async {
    setState(() {
      _isSearching = true;
      _searchError = null;
    });
    try {
      final results = await _firestoreService.discoverOrganizations(limit: 25);
      if (!mounted) return;
      setState(() {
        _discoveredOrgs = results;
        _isSearching = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSearching = false;
        _searchError = 'Unable to load organizations. Check your connection and retry.';
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
      _searchError = null;
    });
    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _loadInitialOrganizations();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      setState(() {
        _isSearching = true;
        _searchError = null;
      });
      try {
        final results = await _firestoreService.discoverOrganizations(query: trimmed);
        if (!mounted) return;
        setState(() {
          _discoveredOrgs = results;
          _isSearching = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isSearching = false;
          _searchError = 'Search failed. Please try again.';
        });
      }
    });
  }

  Future<void> _requestToJoin(Organization org) async {
    if (_isSubmittingAction) return;
    setState(() {
      _isSubmittingAction = true;
      _actionStatusMessage = 'Submitting join request to ${org.name}...';
    });
    try {
      final resolvedName = widget.currentUserName.trim().isNotEmpty
          ? widget.currentUserName.trim()
          : (widget.currentUserEmail.trim().isNotEmpty
              ? widget.currentUserEmail.trim().split('@').first
              : '');
      final outcome = await _groupService.submitJoinRequest(
        organization: org,
        userId: widget.currentUserId,
        applicantName: resolvedName,
        applicantEmail: widget.currentUserEmail,
        applicantPhotoUrl: widget.currentUserPhotoUrl,
      );
      if (!mounted) return;
      setState(() {
        _isSubmittingAction = false;
        _actionStatusMessage = null;
        if (outcome.result.outcome == OrganizationJoinOutcome.pendingApproval ||
            outcome.result.outcome == OrganizationJoinOutcome.alreadyPending) {
          _pendingOrgIdsLocal.add(org.id);
        }
      });

      if (outcome.result.isJoined && outcome.result.organization != null) {
        await widget.onOpenOrganization(outcome.result.organization!);
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(outcome.result.message),
          backgroundColor:
              outcome.result.outcome == OrganizationJoinOutcome.pendingApproval
                  ? TrueLapColors.emeraldVerified
                  : TrueLapColors.amberWarning,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmittingAction = false;
        _actionStatusMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to submit join request: $e'),
          backgroundColor: TrueLapColors.falseStartRed,
        ),
      );
    }
  }

  Future<void> _handleCodeOrQrJoin(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _isSubmittingAction) return;
    setState(() {
      _isSubmittingAction = true;
      _actionStatusMessage = 'Looking up organization...';
    });
    try {
      if (widget.onJoinByCodeOrQr != null) {
        await widget.onJoinByCodeOrQr!(trimmed);
        if (!mounted) return;
        setState(() {
          _isSubmittingAction = false;
          _actionStatusMessage = null;
        });
        return;
      }

      final parsed = OrganizationGroupService.parseJoinPayload(trimmed);
      final query = parsed.orgId ?? parsed.code ?? trimmed;
      final matches = await _firestoreService.discoverOrganizations(query: query);
      if (!mounted) return;
      if (matches.isEmpty) {
        setState(() {
          _isSubmittingAction = false;
          _actionStatusMessage = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No organization found for "$trimmed".'),
            backgroundColor: TrueLapColors.amberWarning,
          ),
        );
        return;
      }
      setState(() {
        _isSubmittingAction = false;
        _actionStatusMessage = null;
      });
      await _requestToJoin(matches.first);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmittingAction = false;
        _actionStatusMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error joining organization: $e'),
          backgroundColor: TrueLapColors.falseStartRed,
        ),
      );
    }
  }

  Future<void> _cancelRequest(OrganizationJoinRequest req) async {
    try {
      await _groupService.cancelJoinRequest(req);
      if (!mounted) return;
      setState(() {
        _pendingOrgIdsLocal.remove(req.organizationId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Join request cancelled.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not cancel request: $e'),
          backgroundColor: TrueLapColors.falseStartRed,
        ),
      );
    }
  }

  OrganizationJoinRequest? _latestRequestForOrg(String orgId) {
    final matches = widget.userJoinRequests
        .where((r) => r.organizationId == orgId)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return matches.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    final borderColor = isDark ? TrueLapColors.cardBorder : theme.dividerColor;

    final mergedById = <String, Organization>{
      for (final org in widget.knownOrganizations) org.id: org,
      for (final org in _discoveredOrgs) org.id: org,
    };
    final q = _searchQuery.trim().toLowerCase();
    final filteredOrgs = mergedById.values.where((org) {
      if (org.isPendingDelete || org.status == 'deleted') return false;
      if (q.isEmpty) return true;
      return org.name.toLowerCase().contains(q) ||
          org.type.toLowerCase().contains(q) ||
          org.address.toLowerCase().contains(q) ||
          org.description.toLowerCase().contains(q) ||
          org.id.toLowerCase().contains(q) ||
          org.effectiveJoinCode.toLowerCase().contains(q);
    }).toList();

    final approvedRequests = widget.userJoinRequests
        .where((r) => r.isApproved)
        .toList();

    return Scaffold(
      key: const Key('screen_organization_onboarding'),
      backgroundColor:
          isDark ? TrueLapColors.darkBackground : theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Join or Create Organization'),
        automaticallyImplyLeading: false,
        actions: [
          if (widget.onSignOut != null)
            TextButton.icon(
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Sign Out'),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.noticeMessage != null &&
                      widget.noticeMessage!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: TrueLapColors.amberWarning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: TrueLapColors.amberWarning.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline,
                              color: TrueLapColors.amberWarning, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.noticeMessage!,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (approvedRequests.isNotEmpty) ...[
                    ...approvedRequests.map((req) => _buildApprovedBanner(req)),
                    const SizedBox(height: 14),
                  ],
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: TrueLapColors.cyanAccent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.business_outlined,
                                size: 28,
                                color: TrueLapColors.cyanAccent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Discover & Join an Organization',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Search by name, enter an organization code, or scan an invitation QR code.',
                                    style: TextStyle(
                                      color: TrueLapColors.textMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        if (_actionStatusMessage != null) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _actionStatusMessage!,
                                style: const TextStyle(
                                  color: TrueLapColors.cyanAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ],
                        // Wireframe 3-segment pill bar: Search | Code | QR
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: isDark ? TrueLapColors.darkCard : TrueLapColors.lavenderTint,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              for (final entry in const [
                                (0, 'Search', Icons.search),
                                (1, 'Code', Icons.tag),
                                (2, 'QR', Icons.qr_code_scanner),
                              ])
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () async {
                                      setState(() => _selectedModeIndex = entry.$1);
                                      if (entry.$1 == 0) {
                                        _searchFocus.requestFocus();
                                      } else if (entry.$1 == 1) {
                                        _codeFocus.requestFocus();
                                      } else if (entry.$1 == 2 && !_isSubmittingAction) {
                                        final payload = await JoinOrganizationQrDialog.show(context);
                                        if (payload != null && payload.isNotEmpty) {
                                          await _handleCodeOrQrJoin(payload);
                                        }
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 9),
                                      decoration: BoxDecoration(
                                        color: _selectedModeIndex == entry.$1
                                            ? TrueLapColors.violetPrimary
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            entry.$3,
                                            size: 15,
                                            color: _selectedModeIndex == entry.$1
                                                ? Colors.white
                                                : TrueLapColors.slateMuted,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            entry.$2,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: _selectedModeIndex == entry.$1
                                                  ? Colors.white
                                                  : TrueLapColors.slateMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        // Search by Name or Code
                        TextField(
                          key: const Key('field_search_organizations'),
                          controller: _searchCtrl,
                          focusNode: _searchFocus,
                          decoration: InputDecoration(
                            labelText: 'Search organization name or code',
                            hintText: 'e.g., City Athletics Club, School, or ABC1234',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      _onSearchChanged('');
                                    },
                                  )
                                : null,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: _onSearchChanged,
                        ),
                        const SizedBox(height: 12),
                        // Direct Code / QR Row
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('field_join_org_id'),
                                controller: _codeCtrl,
                                focusNode: _codeFocus,
                                textCapitalization: TextCapitalization.characters,
                                decoration: const InputDecoration(
                                  labelText: 'Organization Code or ID',
                                  hintText: 'Enter 7-char Code or Org ID',
                                  prefixIcon: Icon(Icons.tag),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 54,
                              child: OutlinedButton(
                                key: const Key('btn_join_org_by_id'),
                                onPressed: _isSubmittingAction
                                    ? null
                                    : () => _handleCodeOrQrJoin(_codeCtrl.text),
                                child: const Text('Find & Join'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('btn_onboarding_scan_org_qr'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: const Icon(
                            Icons.qr_code_scanner,
                            color: TrueLapColors.cyanAccent,
                          ),
                          label: const Text('Scan Organization QR Code'),
                          onPressed: _isSubmittingAction
                              ? null
                              : () async {
                                  final payload =
                                      await JoinOrganizationQrDialog.show(context);
                                  if (payload != null && payload.isNotEmpty) {
                                    await _handleCodeOrQrJoin(payload);
                                  }
                                },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  // Search Results
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _searchQuery.trim().isEmpty
                            ? 'Organizations'
                            : 'Search Results (${filteredOrgs.length})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_isSearching)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_searchError != null)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: TrueLapColors.falseStartRed.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: TrueLapColors.falseStartRed.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: TrueLapColors.falseStartRed),
                          const SizedBox(width: 10),
                          Expanded(child: Text(_searchError!)),
                          TextButton(
                            onPressed: () => _onSearchChanged(_searchQuery),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  else if (filteredOrgs.isEmpty && !_isSearching)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.search_off,
                              size: 36, color: TrueLapColors.textMuted),
                          const SizedBox(height: 8),
                          Text(
                            _searchQuery.trim().isEmpty
                                ? 'No organizations available yet. Search by code or create a new one.'
                                : 'No organizations found matching "$_searchQuery".',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: TrueLapColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...filteredOrgs.map(
                      (org) => _buildOrganizationCard(context, org),
                    ),
                  if (widget.userJoinRequests.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      'My Join Requests',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...widget.userJoinRequests.map(
                      (req) => _buildMyJoinRequestTile(context, req),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? TrueLapColors.darkCard : TrueLapColors.iceBlueTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? TrueLapColors.cardBorder : TrueLapColors.iceBlueBorder,
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, size: 18, color: TrueLapColors.navyPrimary),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Request will be sent to the organization owner for approval.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    key: const Key('btn_onboarding_create_org'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.violetPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    icon: const Icon(Icons.add_business_outlined),
                    label: const Text(
                      'Create New Organization',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    onPressed: () async {
                      // Delegated to caller's create organization dialog
                      await widget.onCreateOrganization(
                        Organization(
                          id: '',
                          name: '',
                          type: 'Sports Club',
                          address: '',
                          createdAt: DateTime.now(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildApprovedBanner(OrganizationJoinRequest req) {
    final matchingOrg = widget.knownOrganizations
            .where((o) => o.id == req.organizationId)
            .firstOrNull ??
        _discoveredOrgs.where((o) => o.id == req.organizationId).firstOrNull;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TrueLapColors.emeraldVerified.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: TrueLapColors.emeraldVerified.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle, color: TrueLapColors.emeraldVerified),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Organization Approved',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: TrueLapColors.emeraldVerified,
                  ),
                ),
                Text(
                  'Your request to join ${req.organizationName.isNotEmpty ? req.organizationName : req.organizationId} was approved!',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            key: Key('btn_open_approved_org_${req.organizationId}'),
            style: ElevatedButton.styleFrom(
              backgroundColor: TrueLapColors.trackOrange,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final org = matchingOrg ??
                  await _firestoreService.getOrganization(req.organizationId);
              if (org != null) {
                await widget.onOpenOrganization(org);
              }
            },
            child: const Text('Open Organization'),
          ),
        ],
      ),
    );
  }

  Widget _buildOrganizationCard(BuildContext context, Organization org) {
    final uid = widget.currentUserId;
    final isMember = org.memberIds.contains(uid) ||
        org.adminIds.contains(uid) ||
        org.createdBy == uid;
    final latestReq = _latestRequestForOrg(org.id);
    final isPending = !isMember &&
        (org.pendingMemberIds.contains(uid) ||
            _pendingOrgIdsLocal.contains(org.id) ||
            (latestReq?.isPending ?? false));
    final isApproved = !isMember && (latestReq?.isApproved ?? false);
    final isRejected = !isMember && !isPending && (latestReq?.isRejected ?? false);

    String statusLabel = 'Not Joined';
    Color statusColor = TrueLapColors.textMuted;
    if (isMember) {
      statusLabel = 'Member';
      statusColor = TrueLapColors.emeraldVerified;
    } else if (isApproved) {
      statusLabel = 'Approved';
      statusColor = TrueLapColors.emeraldVerified;
    } else if (isPending) {
      statusLabel = 'Request Pending';
      statusColor = TrueLapColors.amberWarning;
    } else if (isRejected) {
      statusLabel = 'Rejected';
      statusColor = TrueLapColors.falseStartRed;
    }

    final initial = org.name.isNotEmpty ? org.name[0].toUpperCase() : 'O';
    final canReapply = !isRejected || org.allowReapplyAfterRejection;

    return Card(
      key: Key('org_card_${org.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: TrueLapColors.cyanAccent.withValues(alpha: 0.16),
              backgroundImage:
                  (org.logoUrl != null && org.logoUrl!.isNotEmpty)
                      ? NetworkImage(org.logoUrl!)
                      : null,
              child: (org.logoUrl == null || org.logoUrl!.isEmpty)
                  ? Text(
                      initial,
                      style: const TextStyle(
                        color: TrueLapColors.cyanAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          org.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${org.type} • Code: ${org.effectiveJoinCode}${org.address.isNotEmpty ? ' • ${org.address}' : ''}',
                    style: const TextStyle(
                      color: TrueLapColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  if (org.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      org.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (isMember || isApproved)
                        ElevatedButton.icon(
                          key: Key('btn_open_org_${org.id}'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: TrueLapColors.trackOrange,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.login, size: 16),
                          label: const Text('Open Organization'),
                          onPressed: () => widget.onOpenOrganization(org),
                        )
                      else if (isPending) ...[
                        if (latestReq != null)
                          TextButton(
                            onPressed: () => _cancelRequest(latestReq),
                            child: const Text('Cancel Request'),
                          ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          key: Key('btn_pending_org_${org.id}'),
                          onPressed: null,
                          icon: const Icon(Icons.hourglass_top, size: 16),
                          label: const Text('Request Pending'),
                        ),
                      ] else
                        ElevatedButton.icon(
                          key: Key('btn_request_join_org_${org.id}'),
                          onPressed: (_isSubmittingAction || !canReapply)
                              ? null
                              : () => _requestToJoin(org),
                          icon: const Icon(Icons.person_add_alt_1, size: 16),
                          label: Text(
                            !canReapply
                                ? 'Request Declined'
                                : (isRejected
                                    ? 'Request Again'
                                    : 'Request to Join'),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyJoinRequestTile(
      BuildContext context, OrganizationJoinRequest req) {
    final Color color;
    final String label;
    switch (req.status) {
      case JoinRequestStatus.pending:
        color = TrueLapColors.amberWarning;
        label = 'Pending';
      case JoinRequestStatus.approved:
        color = TrueLapColors.emeraldVerified;
        label = 'Approved';
      case JoinRequestStatus.rejected:
        color = TrueLapColors.falseStartRed;
        label = 'Rejected';
      case JoinRequestStatus.cancelled:
        color = TrueLapColors.textMuted;
        label = 'Cancelled';
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(Icons.assignment_ind_outlined, color: color),
        title: Text(
          req.organizationName.isNotEmpty
              ? req.organizationName
              : req.organizationId,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${req.organizationType.isNotEmpty ? '${req.organizationType} • ' : ''}Status: $label',
        ),
        trailing: req.isPending
            ? TextButton(
                onPressed: () => _cancelRequest(req),
                child: const Text('Cancel'),
              )
            : (req.isApproved
                ? ElevatedButton(
                    onPressed: () async {
                      final org = widget.knownOrganizations
                              .where((o) => o.id == req.organizationId)
                              .firstOrNull ??
                          await _firestoreService
                              .getOrganization(req.organizationId);
                      if (org != null) {
                        await widget.onOpenOrganization(org);
                      }
                    },
                    child: const Text('Open'),
                  )
                : Chip(
                    label: Text(
                      label,
                      style: TextStyle(color: color, fontSize: 11),
                    ),
                    backgroundColor: color.withValues(alpha: 0.12),
                  )),
      ),
    );
  }
}
