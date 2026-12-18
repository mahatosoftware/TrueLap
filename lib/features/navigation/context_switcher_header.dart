import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/active_context_manager.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Compact header context switcher:
/// [ Org Logo/Icon ] Org Name ▼  •  [ Tournament Name ▼ ]
class CompactContextSwitcherBar extends StatelessWidget {
  final ActiveContextManager contextManager;
  final List<Organization> organizations;
  final List<Tournament> tournaments;
  final ValueChanged<Organization> onSelectOrganization;
  final ValueChanged<Tournament> onSelectTournament;
  final VoidCallback onCreateOrganization;
  final VoidCallback onJoinOrganization;
  final VoidCallback? onCreateTournament;
  final Future<void> Function(Tournament)? onReopenAndActivateTournament;

  const CompactContextSwitcherBar({
    super.key,
    required this.contextManager,
    required this.organizations,
    required this.tournaments,
    required this.onSelectOrganization,
    required this.onSelectTournament,
    required this.onCreateOrganization,
    required this.onJoinOrganization,
    this.onCreateTournament,
    this.onReopenAndActivateTournament,
  });

  void _openOrganizationSwitcher(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 720;
    final currentRole = contextManager.activeOrganizationRole;
    final roleLabel = currentRole != null
        ? HierarchicalPermissions.orgRoleDisplayName(currentRole)
        : 'Member';

    Widget content(BuildContext sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.business, color: TrueLapColors.cyanAccent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      contextManager.activeOrganizationName.isNotEmpty
                          ? contextManager.activeOrganizationName
                          : 'Organizations',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (contextManager.activeOrganizationId.isNotEmpty)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(roleLabel, style: const TextStyle(fontSize: 11)),
                    ),
                ],
              ),
              const Divider(),
              if (organizations.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No organizations yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: TrueLapColors.textMuted),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: organizations.length,
                    itemBuilder: (_, i) {
                      final org = organizations[i];
                      final isSelected = org.id == contextManager.activeOrganizationId;
                      final role = contextManager.currentUserId.isNotEmpty
                          ? contextManager.rbacService
                              .getOrgMember(org.id, contextManager.currentUserId)
                              ?.role
                          : null;
                      return ListTile(
                        leading: Icon(
                          isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                          color: TrueLapColors.cyanAccent,
                        ),
                        title: Text(org.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${org.type}${role != null ? ' • ${HierarchicalPermissions.orgRoleDisplayName(role)}' : ''}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          onSelectOrganization(org);
                        },
                      );
                    },
                  ),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    key: const Key('btn_switcher_join_org'),
                    icon: const Icon(Icons.qr_code_scanner, size: 16),
                    label: const Text('Join Organization'),
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      onJoinOrganization();
                    },
                  ),
                  ElevatedButton.icon(
                    key: const Key('btn_switcher_create_org'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.trackOrange,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.add_business, size: 16),
                    label: const Text('Create Organization'),
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      onCreateOrganization();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (isMobile) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: content,
      );
    } else {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: content(ctx),
          ),
        ),
      );
    }
  }

  void _openTournamentSwitcher(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 720;
    final orgTournaments = tournaments
        .where((t) =>
            (contextManager.activeOrganizationId.isEmpty ||
                t.orgId == contextManager.activeOrganizationId) &&
            !t.isDeleted)
        .toList()
      ..sort((a, b) {
        if (a.isClosed != b.isClosed) return a.isClosed ? 1 : -1;
        return b.startDate.compareTo(a.startDate);
      });

    Widget content(BuildContext sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.emoji_events, color: TrueLapColors.amberWarning),
                  SizedBox(width: 8),
                  Text(
                    'Switch Tournament',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const Divider(),
              if (orgTournaments.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No active tournaments in this organization.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: TrueLapColors.textMuted),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: orgTournaments.length,
                    itemBuilder: (_, i) {
                      final t = orgTournaments[i];
                      final isSelected = t.id == contextManager.activeTournamentId;
                      final tRole = contextManager.currentUserId.isNotEmpty
                          ? contextManager.rbacService.resolveTournamentRole(
                              tournamentId: t.id,
                              organizationId: t.orgId,
                              userId: contextManager.currentUserId,
                            )
                          : null;
                      return ListTile(
                        leading: Icon(
                          isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                          color: t.isClosed ? Colors.amber : TrueLapColors.cyanAccent,
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            if (isSelected)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: TrueLapColors.cyanAccent.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'ACTIVE',
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: TrueLapColors.cyanAccent),
                                ),
                              )
                            else if (t.isClosed)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'CLOSED',
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.amber),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          '${DateFormat('MMM d, y').format(t.startDate)} • ${t.isClosed ? 'Closed' : 'Active'}${tRole != null ? ' • ${HierarchicalPermissions.tournamentRoleDisplayName(tRole)}' : ''}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: t.isClosed && onReopenAndActivateTournament != null
                            ? TextButton(
                                key: Key('btn_switcher_mark_active_${t.id}'),
                                onPressed: () {
                                  Navigator.of(sheetCtx).pop();
                                  onReopenAndActivateTournament!(t);
                                },
                                child: const Text('Mark Active', style: TextStyle(fontSize: 11)),
                              )
                            : null,
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          if (t.isClosed && onReopenAndActivateTournament != null) {
                            onReopenAndActivateTournament!(t);
                          } else {
                            onSelectTournament(t);
                          }
                        },
                      );
                    },
                  ),
                ),
              if (onCreateTournament != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    key: const Key('btn_switcher_create_tournament'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.trackOrange,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('New Tournament'),
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      onCreateTournament!();
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (isMobile) {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: content,
      );
    } else {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: content(ctx),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface;
    final borderColor = isDark ? TrueLapColors.cardBorder : theme.dividerColor;

    return ListenableBuilder(
      listenable: contextManager,
      builder: (context, _) {
        final orgName = contextManager.activeOrganizationName.isNotEmpty
            ? contextManager.activeOrganizationName
            : 'Select Organization';
        final trnName = contextManager.activeTournamentName.isNotEmpty
            ? contextManager.activeTournamentName
            : 'No Active Tournament';

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            children: [
              // Organization Selector Pill
              Flexible(
                child: InkWell(
                  key: const Key('header_org_switcher'),
                  borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
                  onTap: () => _openOrganizationSwitcher(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: TrueLapColors.softTint(
                        context,
                        TrueLapColors.secondaryTeal,
                        lightPastel: TrueLapColors.pastelTeal,
                      ),
                      borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
                      border: Border.all(
                        color: TrueLapColors.softBorder(context, TrueLapColors.secondaryTeal),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.business_rounded,
                          size: 14,
                          color: TrueLapColors.secondaryTeal,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            orgName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: TrueLapColors.secondaryTeal,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Tournament Selector Pill
              Flexible(
                child: InkWell(
                  key: const Key('header_tournament_switcher'),
                  borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
                  onTap: () => _openTournamentSwitcher(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: TrueLapColors.softTint(
                        context,
                        TrueLapColors.primaryBlue,
                        lightPastel: TrueLapColors.pastelBlue,
                      ),
                      borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
                      border: Border.all(
                        color: TrueLapColors.softBorder(context, TrueLapColors.primaryBlue),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.emoji_events_rounded,
                          size: 14,
                          color: TrueLapColors.primaryBlue,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            trnName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: TrueLapColors.primaryBlue,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (contextManager.isLoading)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              if (contextManager.needsMembershipVerification)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Tooltip(
                    message: 'Offline: cached context shown; permissions need verification',
                    child: Icon(Icons.cloud_off, size: 15, color: Colors.amber),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
