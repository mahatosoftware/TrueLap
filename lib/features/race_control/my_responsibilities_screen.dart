import 'package:flutter/material.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Personalized "My Responsibilities" dashboard showing:
/// - My Tournaments
/// - My Upcoming Races & Role-Specific Tasks
/// - Notifications with Acknowledge action
class MyResponsibilitiesScreen extends StatelessWidget {
  final String currentUserId;
  final HierarchicalRbacService rbacService;
  final List<Tournament> tournaments;
  final ValueChanged<Tournament>? onOpenTournament;
  final ValueChanged<RaceAssignment>? onOpenAssignment;

  const MyResponsibilitiesScreen({
    super.key,
    required this.currentUserId,
    required this.rbacService,
    required this.tournaments,
    this.onOpenTournament,
    this.onOpenAssignment,
  });

  String _actionHintForRole(RaceRole role) {
    switch (role) {
      case RaceRole.starter:
        return 'Open Starter Console';
      case RaceRole.finishLineRecorder:
        return 'Open Finish Capture';
      case RaceRole.lapRecorder:
        return 'Open Lap Counter';
      case RaceRole.raceJudge:
        return 'Review & Approve Results';
      case RaceRole.raceOperator:
        return 'Open Race Console';
      case RaceRole.raceViewer:
        return 'View Live Scoreboard';
    }
  }

  IconData _iconForRole(RaceRole role) {
    switch (role) {
      case RaceRole.starter:
        return Icons.sports;
      case RaceRole.finishLineRecorder:
        return Icons.photo_camera;
      case RaceRole.lapRecorder:
        return Icons.repeat;
      case RaceRole.raceJudge:
        return Icons.gavel;
      case RaceRole.raceOperator:
        return Icons.speed;
      case RaceRole.raceViewer:
        return Icons.tv;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: rbacService,
      builder: (context, _) {
        final responsibilities = rbacService.getMyResponsibilities(currentUserId);
        final notifications = rbacService
            .getNotificationsForUser(currentUserId)
            .where((n) => !n.isAcknowledged)
            .toList();
        final accessibleTournaments = tournaments.where((t) {
          return rbacService.resolveTournamentRole(
                tournamentId: t.id,
                organizationId: t.orgId,
                userId: currentUserId,
              ) !=
              null;
        }).toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('My Responsibilities'),
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                if (notifications.isNotEmpty) ...[
                  const Text(
                    'Notifications',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...notifications.map(
                    (n) => Card(
                      color: TrueLapColors.cyanAccent.withValues(alpha: 0.1),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.notifications_active, color: TrueLapColors.cyanAccent),
                        title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(n.message, style: const TextStyle(fontSize: 12)),
                        trailing: TextButton(
                          key: Key('btn_ack_notif_${n.id}'),
                          onPressed: () => rbacService.acknowledgeNotification(n.id),
                          child: const Text('Acknowledge'),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const Text(
                  'My Responsibilities & Upcoming Races',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (responsibilities.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'No race official responsibilities assigned to you yet.',
                        style: TextStyle(color: TrueLapColors.textMuted),
                      ),
                    ),
                  )
                else
                  ...responsibilities.map((a) {
                    final roleName = HierarchicalPermissions.raceRoleDisplayName(a.role);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        key: Key('responsibility_tile_${a.raceId}_${a.role.name}'),
                        leading: CircleAvatar(
                          backgroundColor: TrueLapColors.electricBlue.withValues(alpha: 0.2),
                          child: Icon(_iconForRole(a.role), color: TrueLapColors.cyanAccent),
                        ),
                        title: Text('${a.raceName} – $roleName', style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(_actionHintForRole(a.role), style: const TextStyle(fontSize: 12)),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: onOpenAssignment != null ? () => onOpenAssignment!(a) : null,
                      ),
                    );
                  }),
                const SizedBox(height: 16),
                const Text(
                  'My Tournaments',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (accessibleTournaments.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'No accessible tournaments in your current organizations.',
                        style: TextStyle(color: TrueLapColors.textMuted),
                      ),
                    ),
                  )
                else
                  ...accessibleTournaments.map((t) {
                    final tRole = rbacService.resolveTournamentRole(
                      tournamentId: t.id,
                      organizationId: t.orgId,
                      userId: currentUserId,
                    );
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.emoji_events_outlined, color: TrueLapColors.amberWarning),
                        title: Text(t.name),
                        subtitle: Text(
                          '${t.venue} • Role: ${tRole != null ? HierarchicalPermissions.tournamentRoleDisplayName(tRole) : 'Viewer'}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: onOpenTournament != null ? () => onOpenTournament!(t) : null,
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
