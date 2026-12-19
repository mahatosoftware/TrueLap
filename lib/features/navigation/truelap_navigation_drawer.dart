import 'package:flutter/material.dart';
import 'package:truelap/core/auth/tournament_rbac_models.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// All logical destinations organized across the 6 drawer sections (A–F).
enum TrueLapNavDestination {
  // A. Tournament Workspace
  myResponsibilities,
  tournamentDashboard,
  organizations,
  membersPermissions,
  switchTournament,
  closeTournament,
  categoriesEvents,
  participants,
  raceSchedule,

  // B. Race Operations
  raceControl,
  liveRace,
  raceHistory,

  // C. Results
  eventResults,
  rankings,
  medalTally,
  reportsExports,

  // D. Devices
  deviceHub,
  registeredDevices,
  deviceHealth,

  // E. Administration
  tournamentSettings,
  trackConfiguration,
  qualificationRules,
  userRoleManagement,

  // F. General
  appSettings,
  helpSupport,
  aboutTrueLap,
  cloudSync,
  signOut,
}

/// Material 3 Navigation Drawer with Active Tournament Header, 6 organized sections,
/// and distinct visual emphasis for Race Control.
class TrueLapNavigationDrawer extends StatelessWidget {
  final String activeTournamentName;
  final String? activeRaceLabel;
  final bool hasActiveRace;
  final TrueLapNavDestination selectedDestination;
  final bool isPermanent;
  final bool isAuthenticated;
  final String? userDisplayName;
  final TournamentRole effectiveRole;
  final Set<String>? effectivePermissions;
  final void Function(TrueLapNavDestination destination) onSelect;

  const TrueLapNavigationDrawer({
    super.key,
    required this.activeTournamentName,
    this.activeRaceLabel,
    this.hasActiveRace = false,
    required this.selectedDestination,
    this.isPermanent = false,
    this.isAuthenticated = false,
    this.userDisplayName,
    this.effectiveRole = TournamentRole.owner,
    this.effectivePermissions,
    required this.onSelect,
  });

  bool _has(String perm) {
    final perms = effectivePermissions ?? TournamentRoleMatrix.permissionsFor(effectiveRole);
    return perms.contains(perm);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Drawer(
      backgroundColor: isDark ? TrueLapColors.darkSurface : theme.colorScheme.surface,
      shape: isPermanent
          ? const RoundedRectangleBorder(borderRadius: BorderRadius.zero)
          : const RoundedRectangleBorder(
              borderRadius: BorderRadius.horizontal(right: Radius.circular(20)),
            ),
      child: SafeArea(
        child: Column(
          children: [
              // Modern Deep Navy to Primary Blue Sports-Tech Header
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 18, 12, 16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [TrueLapColors.deepNavy, TrueLapColors.primaryBlue],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border(
                    bottom: BorderSide(color: TrueLapColors.secondaryTeal, width: 3),
                  ),
                ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.directions_run_rounded, color: Colors.white, size: 20),
                      const SizedBox(width: 6),
                      const Text(
                        'TRUE LAP',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'PRO',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    activeTournamentName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Active Tournament',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton.icon(
                        key: const Key('btn_drawer_switch_tournament'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => onSelect(TrueLapNavDestination.switchTournament),
                        icon: const Icon(Icons.swap_horiz, size: 16, color: Colors.white),
                        label: const Text('Switch', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                      if (_has(TournamentPermissions.archiveTournament)) ...[
                        const SizedBox(width: 4),
                        Tooltip(
                          message: 'Close / Archive Tournament',
                          child: InkWell(
                            key: const Key('btn_drawer_close_tournament'),
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => onSelect(TrueLapNavDestination.closeTournament),
                            child: const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(Icons.archive_outlined, size: 16, color: Colors.amber),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // Prominent Race Control Quick-Return Card (only for operational/authorized roles)
            if (_has(TournamentPermissions.accessRaceControl) ||
                _has(TournamentPermissions.startRace) ||
                _has(TournamentPermissions.capturePhotoFinish))
              Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: Material(
                color: selectedDestination == TrueLapNavDestination.raceControl
                    ? TrueLapColors.electricBlue
                    : TrueLapColors.electricBlue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: const Key('drawer_item_race_control'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onSelect(TrueLapNavDestination.raceControl),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.speed,
                          color: selectedDestination == TrueLapNavDestination.raceControl
                              ? Colors.white
                              : TrueLapColors.cyanAccent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Race Control',
                                style: TextStyle(
                                  color: selectedDestination == TrueLapNavDestination.raceControl
                                      ? Colors.white
                                      : theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              if (activeRaceLabel != null)
                                Text(
                                  activeRaceLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: selectedDestination == TrueLapNavDestination.raceControl
                                        ? Colors.white70
                                        : TrueLapColors.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (hasActiveRace)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: TrueLapColors.falseStartRed,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'LIVE',
                              style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Organized Sections A–F (filtered dynamically by RBAC permissions)
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                children: [
                  _sectionHeader(context, 'A. TOURNAMENT WORKSPACE'),
                  _navTile(context, TrueLapNavDestination.myResponsibilities, Icons.assignment_ind_outlined, 'My Responsibilities', key: const Key('drawer_item_my_responsibilities')),
                  _navTile(context, TrueLapNavDestination.tournamentDashboard, Icons.account_tree_outlined, 'Tournament Dashboard', key: const Key('drawer_item_tournaments')),
                  _navTile(context, TrueLapNavDestination.organizations, Icons.business_outlined, 'Organizations', key: const Key('drawer_item_organizations')),
                  if (_has(TournamentPermissions.manageMembers) || _has(TournamentPermissions.viewAuditLog))
                    _navTile(context, TrueLapNavDestination.membersPermissions, Icons.group_add_outlined, 'Members & Permissions', key: const Key('drawer_item_members_permissions')),
                  if (_has(TournamentPermissions.manageCategoriesEvents))
                    _navTile(context, TrueLapNavDestination.categoriesEvents, Icons.category_outlined, 'Categories & Events'),
                  if (_has(TournamentPermissions.manageParticipants))
                    _navTile(context, TrueLapNavDestination.participants, Icons.people_outline, 'Participants'),
                  _navTile(context, TrueLapNavDestination.raceSchedule, Icons.schedule_outlined, 'Race Schedule'),

                  if (_has(TournamentPermissions.accessRaceControl) ||
                      _has(TournamentPermissions.startRace) ||
                      _has(TournamentPermissions.capturePhotoFinish)) ...[
                    const Divider(height: 18),
                    _sectionHeader(context, 'B. RACE OPERATIONS'),
                    _navTile(context, TrueLapNavDestination.liveRace, Icons.play_circle_outline, 'Live Race'),
                    if (_has(TournamentPermissions.capturePhotoFinish) || _has(TournamentPermissions.accessRaceControl))
                      _navTile(context, TrueLapNavDestination.raceHistory, Icons.video_library_outlined, 'Race History & Recordings'),
                  ],

                  const Divider(height: 18),
                  _sectionHeader(context, 'C. RESULTS'),
                  _navTile(context, TrueLapNavDestination.eventResults, Icons.emoji_events_outlined, 'Event Results', key: const Key('drawer_item_results')),
                  _navTile(context, TrueLapNavDestination.rankings, Icons.format_list_numbered, 'Rankings'),
                  _navTile(context, TrueLapNavDestination.medalTally, Icons.military_tech_outlined, 'Medal Tally'),
                  if (_has(TournamentPermissions.viewAllResults))
                    _navTile(context, TrueLapNavDestination.reportsExports, Icons.picture_as_pdf_outlined, 'Reports & Exports'),

                  if (_has(TournamentPermissions.adminDevices) || _has(TournamentPermissions.coordinateDevices)) ...[
                    const Divider(height: 18),
                    _sectionHeader(context, 'D. DEVICES'),
                    _navTile(context, TrueLapNavDestination.deviceHub, Icons.hub_outlined, 'Device Hub', key: const Key('drawer_item_device_hub')),
                    _navTile(context, TrueLapNavDestination.registeredDevices, Icons.devices_other, 'Registered Devices'),
                    _navTile(context, TrueLapNavDestination.deviceHealth, Icons.monitor_heart_outlined, 'Device Health'),
                  ],

                  if (_has(TournamentPermissions.manageDetails) || _has(TournamentPermissions.manageMembers)) ...[
                    const Divider(height: 18),
                    _sectionHeader(context, 'E. ADMINISTRATION'),
                    if (_has(TournamentPermissions.manageDetails)) ...[
                      _navTile(context, TrueLapNavDestination.tournamentSettings, Icons.tune, 'Tournament Settings'),
                      _navTile(context, TrueLapNavDestination.trackConfiguration, Icons.straighten, 'Track Configuration'),
                      _navTile(context, TrueLapNavDestination.qualificationRules, Icons.rule, 'Qualification Rules'),
                    ],
                    _navTile(
                      context,
                      TrueLapNavDestination.userRoleManagement,
                      Icons.admin_panel_settings_outlined,
                      _has(TournamentPermissions.manageMembers)
                          ? 'User & Role Management'
                          : 'Organization Members',
                    ),
                  ] else ...[
                    const Divider(height: 18),
                    _sectionHeader(context, 'E. ORGANIZATION'),
                    _navTile(
                      context,
                      TrueLapNavDestination.userRoleManagement,
                      Icons.groups_outlined,
                      'Organization Members',
                    ),
                  ],

                  const Divider(height: 18),
                  _sectionHeader(context, 'F. GENERAL'),
                  _navTile(context, TrueLapNavDestination.cloudSync, Icons.cloud_upload_outlined, 'Cloud Sync (Firestore)', key: const Key('btn_sync_firestore')),
                  _navTile(context, TrueLapNavDestination.appSettings, Icons.settings_outlined, 'App Settings & Theme', key: const Key('drawer_item_app_settings')),
                  _navTile(context, TrueLapNavDestination.helpSupport, Icons.help_outline, 'Help & Support'),
                  _navTile(context, TrueLapNavDestination.aboutTrueLap, Icons.info_outline, 'About TrueLap'),
                  _navTile(
                    context,
                    TrueLapNavDestination.signOut,
                    Icons.logout,
                    isAuthenticated ? 'Sign Out (${userDisplayName ?? 'User'})' : 'Sign Out',
                    key: const Key('btn_logout'),
                    isDestructive: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
          color: TrueLapColors.textMuted,
        ),
      ),
    );
  }

  Widget _navTile(
    BuildContext context,
    TrueLapNavDestination dest,
    IconData icon,
    String label, {
    Key? key,
    bool isDestructive = false,
  }) {
    final selected = selectedDestination == dest;
    final theme = Theme.of(context);
    final color = isDestructive
        ? TrueLapColors.falseStartRed
        : (selected ? TrueLapColors.cyanAccent : theme.colorScheme.onSurface);

    return ListTile(
      key: key,
      dense: true,
      selected: selected,
      selectedTileColor: TrueLapColors.electricBlue.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      leading: Icon(icon, size: 19, color: color),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.bold : FontWeight.w500,
          color: color,
        ),
      ),
      onTap: () => onSelect(dest),
    );
  }
}
