import 'package:flutter/material.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/features/events/event_entries_screen.dart';
import 'package:truelap/features/events/tournament_schedule_screen.dart';
import 'package:truelap/features/events/tournament_setup_wizard_screen.dart';
import 'package:truelap/features/participants/tournament_participants_screen.dart';
import 'package:truelap/features/reports/organizer_dashboard_screen.dart';
import 'package:truelap/features/reports/winner_announcement_screen.dart';

/// Unified Tournament Management Hub connecting Organizer Dashboard,
/// Central Participant Registry (with CSV import), Event Entries & Heat Generation,
/// and the Approved-Only Medal Tally.
class TournamentManagementHubScreen extends StatefulWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final bool canEdit;
  final bool canPublish;
  final String actorUserId;
  final String actorName;
  final int initialTabIndex;
  final FirestoreService? firestoreService;
  final VoidCallback? onOpenRaceControl;
  final VoidCallback? onOpenReviewCenter;
  final ValueChanged<Tournament>? onTournamentUpdated;

  const TournamentManagementHubScreen({
    super.key,
    required this.controller,
    required this.tournament,
    this.canEdit = true,
    this.canPublish = true,
    this.actorUserId = 'user_director_01',
    this.actorName = 'Meet Organizer',
    this.initialTabIndex = 0,
    this.firestoreService,
    this.onOpenRaceControl,
    this.onOpenReviewCenter,
    this.onTournamentUpdated,
  });

  @override
  State<TournamentManagementHubScreen> createState() =>
      _TournamentManagementHubScreenState();
}

class _TournamentManagementHubScreenState
    extends State<TournamentManagementHubScreen> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex.clamp(0, 4);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final t = widget.controller.tournaments
                .where((item) => item.id == widget.tournament.id)
                .firstOrNull ??
            widget.tournament;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              t.name,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              if (widget.canEdit)
                IconButton(
                  key: const Key('btn_edit_tournament_setup'),
                  tooltip: 'Edit Tournament Setup',
                  icon: const Icon(Icons.edit_note_rounded),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final updated = await Navigator.of(context).push<Tournament>(
                      MaterialPageRoute(
                        builder: (_) => TournamentSetupWizardScreen(
                          mode: TournamentWizardMode.edit,
                          initialTournament: t,
                          orgId: t.orgId,
                          firestoreService: widget.firestoreService,
                          canEdit: widget.canEdit,
                        ),
                      ),
                    );
                    if (updated != null) {
                      await widget.controller.upsertTournament(updated);
                      widget.onTournamentUpdated?.call(updated);
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Tournament setup updated.')),
                      );
                    }
                  },
                ),
            ],
          ),
          body: IndexedStack(
            index: _tabIndex,
            children: [
              OrganizerDashboardScreen(
                controller: widget.controller,
                tournament: t,
                onOpenParticipants: () => setState(() => _tabIndex = 1),
                onOpenRaceEntries: () => setState(() => _tabIndex = 2),
                onOpenHeatManagement: () => setState(() => _tabIndex = 2),
                onOpenRaceControl: widget.onOpenRaceControl,
                onOpenReviewCenter: widget.onOpenReviewCenter,
                onOpenMedalTally: () => setState(() => _tabIndex = 4),
              ),
              TournamentParticipantsScreen(
                controller: widget.controller,
                tournament: t,
                canEdit: widget.canEdit,
              ),
              EventEntriesScreen(
                controller: widget.controller,
                tournament: t,
                canEdit: widget.canEdit,
              ),
              TournamentScheduleScreen(
                controller: widget.controller,
                tournament: t,
                canEdit: widget.canEdit,
                actorName: widget.actorName,
              ),
              WinnerAnnouncementDashboard(
                controller: widget.controller,
                tournament: t,
                actorUserId: widget.actorUserId,
                actorName: widget.actorName,
                canPublish: widget.canPublish,
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (i) => setState(() => _tabIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard_rounded),
                label: 'Dashboard',
              ),
              NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups_rounded),
                label: 'Participants',
              ),
              NavigationDestination(
                icon: Icon(Icons.how_to_reg_outlined),
                selectedIcon: Icon(Icons.how_to_reg_rounded),
                label: 'Entries',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'Schedule',
              ),
              NavigationDestination(
                icon: Icon(Icons.emoji_events_outlined),
                selectedIcon: Icon(Icons.emoji_events_rounded),
                label: 'Medals',
              ),
            ],
          ),
        );
      },
    );
  }
}
