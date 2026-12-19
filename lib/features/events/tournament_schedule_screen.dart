import 'package:flutter/material.dart';
import 'package:truelap/core/models/schedule_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/intelligent_scheduler_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Intelligent Tournament Timetable screen for generating, reviewing,
/// resolving conflicts, manually adjusting, and publishing the schedule.
class TournamentScheduleScreen extends StatefulWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final bool canEdit;
  final String actorName;

  const TournamentScheduleScreen({
    super.key,
    required this.controller,
    required this.tournament,
    this.canEdit = true,
    this.actorName = 'Meet Organizer',
  });

  @override
  State<TournamentScheduleScreen> createState() =>
      _TournamentScheduleScreenState();
}

class _TournamentScheduleScreenState extends State<TournamentScheduleScreen> {
  TournamentScheduleConfig? _config;
  TournamentSchedule? _schedule;
  int _selectedDay = 0;

  Tournament get _tournament =>
      widget.controller.tournaments
          .where((t) => t.id == widget.tournament.id)
          .firstOrNull ??
      widget.tournament;

  TournamentScheduleConfig _ensureConfig(Tournament t) {
    return _config ??= TournamentScheduleConfig(
      startDate: t.startDate,
      endDate: t.endDate,
      availableFieldFacilities: t.trackConfig.fieldAreas.isNotEmpty
          ? t.trackConfig.fieldAreas
          : const ['Long Jump Pit A', 'High Jump Mat', 'Throwing Circle'],
    );
  }

  String _fmtTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final t = _tournament;
    final cfg = _ensureConfig(t);
    final schedule = _schedule;

    final daySlots = schedule == null
        ? const <ScheduleSlot>[]
        : schedule.slots.where((s) => s.dayIndex == _selectedDay).toList();

    return Column(
      children: [
        _buildToolbar(context, t, cfg, schedule),
        if (schedule != null && schedule.conflicts.isNotEmpty)
          _buildConflictBanner(schedule),
        if (schedule != null && cfg.totalDays > 1)
          _buildDaySelector(cfg.totalDays),
        Expanded(
          child: schedule == null
              ? _buildEmptyState(context, t, cfg)
              : daySlots.isEmpty
                  ? const Center(child: Text('No sessions scheduled on this day.'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: daySlots.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final slot = daySlots[index];
                        return _buildSlotCard(context, slot, schedule);
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildToolbar(
    BuildContext context,
    Tournament t,
    TournamentScheduleConfig cfg,
    TournamentSchedule? schedule,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (schedule != null)
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text(
                schedule.isPublished
                    ? 'PUBLISHED v${schedule.version}'
                    : 'DRAFT (${schedule.slots.length} items)',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
              backgroundColor: schedule.isPublished
                  ? TrueLapColors.emeraldVerified.withValues(alpha: 0.16)
                  : TrueLapColors.electricBlue.withValues(alpha: 0.12),
            ),
          if (widget.canEdit) ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.tune, size: 16),
              label: const Text('Settings'),
              onPressed: () => _showConfigDialog(context, cfg),
            ),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.auto_awesome, size: 16),
              label: Text(schedule == null ? 'Generate Draft' : 'Regenerate'),
              onPressed: () {
                setState(() {
                  _schedule = IntelligentSchedulerService.generateDraftSchedule(
                    tournament: t,
                    configOverride: cfg,
                  );
                  _selectedDay = 0;
                });
              },
            ),
            if (schedule != null)
              FilledButton.icon(
                icon: const Icon(Icons.publish, size: 16),
                label: const Text('Publish'),
                onPressed: () {
                  try {
                    final pub = IntelligentSchedulerService.publishSchedule(
                      schedule: schedule,
                      publishedBy: widget.actorName,
                    );
                    setState(() => _schedule = pub);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Timetable published (v${pub.version}).'),
                        backgroundColor: TrueLapColors.emeraldVerified,
                      ),
                    );
                  } catch (e) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$e'),
                        backgroundColor: TrueLapColors.falseStartRed,
                      ),
                    );
                  }
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildConflictBanner(TournamentSchedule schedule) {
    final hasErrors = schedule.hasBlockingErrors;
    final color = hasErrors
        ? TrueLapColors.falseStartRed
        : TrueLapColors.amberWarning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: color.withValues(alpha: 0.12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${schedule.errorCount} error(s), ${schedule.warningCount} warning(s) detected',
            style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 12),
          ),
          ...schedule.conflicts.take(3).map(
                (c) => Text('• ${c.message}', style: TextStyle(color: color, fontSize: 11)),
              ),
        ],
      ),
    );
  }

  Widget _buildDaySelector(int totalDays) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          for (int d = 0; d < totalDays; d++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text('Day ${d + 1}'),
                selected: _selectedDay == d,
                onSelected: (_) => setState(() => _selectedDay = d),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSlotCard(
    BuildContext context,
    ScheduleSlot slot,
    TournamentSchedule schedule,
  ) {
    final isBreak = slot.type == ScheduleBlockType.breakInterval ||
        slot.type == ScheduleBlockType.lunch ||
        slot.type == ScheduleBlockType.ceremony ||
        slot.type == ScheduleBlockType.announcement;
    final accent = isBreak
        ? TrueLapColors.amberWarning
        : (slot.type == ScheduleBlockType.fieldSession
            ? TrueLapColors.indigo
            : TrueLapColors.electricBlue);

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: Container(
          width: 58,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _fmtTime(slot.startTime),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: accent,
                ),
              ),
              Text(
                '${slot.durationMinutes}m',
                style: const TextStyle(fontSize: 10),
              ),
            ],
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                slot.title,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
            if (slot.isProvisional)
              const Chip(
                visualDensity: VisualDensity.compact,
                label: Text('PROVISIONAL', style: TextStyle(fontSize: 9)),
              ),
            if (slot.isFixed && !isBreak)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.push_pin_rounded, size: 14),
              ),
          ],
        ),
        subtitle: Text(
          [
            if (slot.subtitle.isNotEmpty) slot.subtitle,
            slot.facilityName,
            if (slot.durationBreakdown.isNotEmpty) slot.durationBreakdown,
          ].join(' • '),
          style: const TextStyle(fontSize: 11),
        ),
        trailing: widget.canEdit && !isBreak
            ? IconButton(
                icon: const Icon(Icons.schedule_outlined, size: 18),
                tooltip: 'Reschedule slot',
                onPressed: () => _showMoveSlotDialog(context, slot, schedule),
              )
            : null,
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    Tournament t,
    TournamentScheduleConfig cfg,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_month_outlined,
                size: 56, color: TrueLapColors.textMuted),
            const SizedBox(height: 12),
            Text(
              'No timetable generated yet',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              '${t.events.length} events • ${cfg.totalDays} day(s) • Min rest ${cfg.minAthleteRestMinutes}m',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            if (widget.canEdit)
              FilledButton.icon(
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Generate Draft Timetable'),
                onPressed: () {
                  setState(() {
                    _schedule = IntelligentSchedulerService.generateDraftSchedule(
                      tournament: t,
                      configOverride: cfg,
                    );
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showConfigDialog(
    BuildContext context,
    TournamentScheduleConfig cfg,
  ) async {
    final restCtrl = TextEditingController(text: '${cfg.minAthleteRestMinutes}');
    final gapCtrl = TextEditingController(text: '${cfg.minRoundProgressionGapMinutes}');
    final turnaroundCtrl = TextEditingController(text: '${cfg.heatTurnaroundMinutes}');
    final devicesCtrl = TextEditingController(text: '${cfg.timingDevicesAvailable}');
    final startHourCtrl = TextEditingController(text: '${cfg.dailyStartMinutes ~/ 60}');
    final endHourCtrl = TextEditingController(text: '${cfg.dailyEndMinutes ~/ 60}');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Schedule Assumptions'),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: startHourCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Start Hour (0-23)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: endHourCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'End Hour (0-23)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: restCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Min Athlete Rest (minutes)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: gapCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Min Round Progression Gap (minutes)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: turnaroundCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Heat Turnaround (m)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: devicesCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Timing Devices',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final sh = (int.tryParse(startHourCtrl.text) ?? 8).clamp(0, 22);
              final eh = (int.tryParse(endHourCtrl.text) ?? 18).clamp(sh + 1, 23);
              setState(() {
                _config = cfg.copyWith(
                  dailyStartMinutes: sh * 60,
                  dailyEndMinutes: eh * 60,
                  minAthleteRestMinutes: (int.tryParse(restCtrl.text) ?? 30).clamp(0, 240),
                  minRoundProgressionGapMinutes: (int.tryParse(gapCtrl.text) ?? 45).clamp(0, 360),
                  heatTurnaroundMinutes: (int.tryParse(turnaroundCtrl.text) ?? 4).clamp(1, 30),
                  timingDevicesAvailable: (int.tryParse(devicesCtrl.text) ?? 1).clamp(1, 10),
                );
              });
              Navigator.pop(ctx);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Future<void> _showMoveSlotDialog(
    BuildContext context,
    ScheduleSlot slot,
    TournamentSchedule schedule,
  ) async {
    final shiftCtrl = TextEditingController(text: '15');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reschedule: ${slot.title}'),
        content: TextField(
          controller: shiftCtrl,
          keyboardType: const TextInputType.numberWithOptions(signed: true),
          decoration: const InputDecoration(
            labelText: 'Shift start time by minutes (e.g. 15 or -10)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final delta = int.tryParse(shiftCtrl.text.trim()) ?? 0;
              final updated = IntelligentSchedulerService.moveSlot(
                schedule: schedule,
                slotId: slot.id,
                newStartTime: slot.startTime.add(Duration(minutes: delta)),
              );
              setState(() => _schedule = updated);
              Navigator.pop(ctx);
            },
            child: const Text('Move & Re-validate'),
          ),
        ],
      ),
    );
  }
}
