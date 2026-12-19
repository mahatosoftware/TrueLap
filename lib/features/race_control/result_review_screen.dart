import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Dedicated Chief Judge / Reviewer queue for inspecting submitted results,
/// requesting corrections with audit history, disqualifying athletes, and approving rankings.
class ResultReviewScreen extends StatefulWidget {
  final TournamentRaceControlController controller;
  final Tournament tournament;
  final String reviewerId;
  final String reviewerName;
  final bool canApprove;
  final void Function(String heatId)? onApproved;

  const ResultReviewScreen({
    super.key,
    required this.controller,
    required this.tournament,
    this.reviewerId = 'user_judge_01',
    this.reviewerName = 'Chief Judge',
    this.canApprove = true,
    this.onApproved,
  });

  @override
  State<ResultReviewScreen> createState() => _ResultReviewScreenState();
}

class _ResultReviewScreenState extends State<ResultReviewScreen> {
  MeetRaceStatus _filter = MeetRaceStatus.awaitingReview;

  List<({TournamentEvent event, TournamentRound round, Heat heat, ResultReviewRecord record})>
      _matchingItems() {
    final items = <({
      TournamentEvent event,
      TournamentRound round,
      Heat heat,
      ResultReviewRecord record
    })>[];
    for (final ev in widget.tournament.events) {
      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          final rec = widget.tournament.reviewRecords[h.id];
          if (rec == null) continue;
          if (rec.status == _filter) {
            items.add((event: ev, round: rd, heat: h, record: rec));
          }
        }
      }
    }
    return items;
  }

  Future<void> _showRequestCorrectionDialog(
    TournamentEvent ev,
    TournamentRound rd,
    Heat h,
  ) async {
    final reasonCtrl = TextEditingController();
    final origCtrl = TextEditingController();
    final revCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Request Correction — ${ev.discipline} H${h.heatNumber}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('field_correction_reason'),
                  controller: reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Correction Reason *',
                    hintText: 'e.g. Lane 3 finish time needs photo-finish re-check',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('field_correction_original'),
                  controller: origCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Original Value (Optional)',
                    hintText: 'e.g. 11.82s',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('field_correction_revised'),
                  controller: revCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Expected / Revised Value (Optional)',
                    hintText: 'e.g. 11.85s',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            key: const Key('btn_confirm_request_correction'),
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.amberWarning, foregroundColor: Colors.black),
            onPressed: () async {
              final reason = reasonCtrl.text.trim();
              if (reason.isEmpty) return;
              Navigator.of(ctx).pop();
              await widget.controller.requestCorrection(
                tournamentId: widget.tournament.id,
                eventId: ev.id,
                roundId: rd.id,
                heatId: h.id,
                reason: reason,
                originalValue: origCtrl.text.trim().isEmpty ? null : origCtrl.text.trim(),
                revisedValue: revCtrl.text.trim().isEmpty ? null : revCtrl.text.trim(),
                reviewerId: widget.reviewerId,
                reviewerName: widget.reviewerName,
              );
              if (mounted) setState(() {});
            },
            child: const Text('Send Back to Official'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDqDialog(TournamentEvent ev, Heat h, RankedAthlete athlete) async {
    final reasonCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Disqualify #${athlete.bibNumber} ${athlete.participantName}'),
        content: TextField(
          key: const Key('field_dq_reason'),
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'DQ Rule / Reason *',
            hintText: 'e.g. Lane infringement (TR17.3)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            key: const Key('btn_confirm_dq'),
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.falseStartRed),
            onPressed: () async {
              final reason = reasonCtrl.text.trim();
              if (reason.isEmpty) return;
              Navigator.of(ctx).pop();
              await widget.controller.disqualifyAthleteInReview(
                tournamentId: widget.tournament.id,
                eventId: ev.id,
                heatId: h.id,
                bibNumber: athlete.bibNumber,
                reason: reason,
                reviewerId: widget.reviewerId,
                reviewerName: widget.reviewerName,
              );
              if (mounted) setState(() {});
            },
            child: const Text('Confirm DQ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _matchingItems();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Awaiting Review'),
                  selected: _filter == MeetRaceStatus.awaitingReview,
                  onSelected: (_) => setState(() => _filter = MeetRaceStatus.awaitingReview),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Correction Requested'),
                  selected: _filter == MeetRaceStatus.correctionRequested,
                  onSelected: (_) => setState(() => _filter = MeetRaceStatus.correctionRequested),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Approved'),
                  selected: _filter == MeetRaceStatus.approved,
                  onSelected: (_) => setState(() => _filter = MeetRaceStatus.approved),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    'No races in "${_filter.label}" state.',
                    style: const TextStyle(color: TrueLapColors.textMuted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  itemBuilder: (_, idx) {
                    final item = items[idx];
                    final ev = item.event;
                    final rd = item.round;
                    final h = item.heat;
                    final rec = item.record;
                    final res = widget.tournament.heatResults[h.id];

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
                                    '${ev.categoryName} — ${ev.discipline} (${rd.displayName} H${h.heatNumber})',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ),
                                Chip(
                                  label: Text(rec.status.label, style: const TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            if (rec.submittedBy != null)
                              Text(
                                'Submitted by ${rec.submittedBy}',
                                style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12),
                              ),
                            const Divider(height: 16),
                            if (res != null)
                              ...res.rankings.map((r) {
                                final markStr = ev.isFieldEvent
                                    ? '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)}m'
                                    : '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)}s';
                                final origMs = rec.originalCapturedMillis[r.bibNumber];
                                final hasDiff = origMs != null && origMs != r.elapsedMillis;
                                final origStr = hasDiff
                                    ? (ev.isFieldEvent
                                        ? '${(origMs / 1000.0).toStringAsFixed(2)}m'
                                        : '${(origMs / 1000.0).toStringAsFixed(2)}s')
                                    : null;
                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    radius: 13,
                                    child: Text('${r.rank}', style: const TextStyle(fontSize: 11)),
                                  ),
                                  title: Text('#${r.bibNumber} ${r.participantName} (${r.teamName})'),
                                  subtitle: Text(
                                    'Lane ${r.laneNumber} • ${r.status == AthleteStatus.finished ? markStr : r.status.name.toUpperCase()}${origStr != null ? ' (Captured: $origStr)' : ''}${r.remark != null ? ' • ${r.remark}' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: hasDiff ? TrueLapColors.amberWarning : null,
                                    ),
                                  ),
                                  trailing: (widget.canApprove && rec.status == MeetRaceStatus.awaitingReview)
                                      ? IconButton(
                                          tooltip: 'Disqualify (DQ)',
                                          icon: const Icon(Icons.gavel_rounded, size: 18, color: TrueLapColors.falseStartRed),
                                          onPressed: () => _showDqDialog(ev, h, r),
                                        )
                                      : null,
                                );
                              }),
                            if (rec.auditLog.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                title: Text(
                                  'Audit Trail (${rec.auditLog.length})',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                children: rec.auditLog.map((a) {
                                  return ListTile(
                                    dense: true,
                                    title: Text('${a.action} by ${a.actorName}', style: const TextStyle(fontSize: 12)),
                                    subtitle: Text(
                                      [
                                        if (a.reason != null) 'Reason: ${a.reason}',
                                        if (a.originalValue != null) 'From: ${a.originalValue}',
                                        if (a.revisedValue != null) 'To: ${a.revisedValue}',
                                      ].join(' • '),
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                            if (widget.canApprove && rec.status == MeetRaceStatus.awaitingReview) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    key: Key('btn_request_correction_${h.id}'),
                                    icon: const Icon(Icons.reply_rounded, size: 18),
                                    label: const Text('Request Correction'),
                                    onPressed: () => _showRequestCorrectionDialog(ev, rd, h),
                                  ),
                                  ElevatedButton.icon(
                                    key: Key('btn_approve_results_${h.id}'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: TrueLapColors.emeraldVerified,
                                      foregroundColor: Colors.black,
                                    ),
                                    icon: const Icon(Icons.verified_rounded, size: 18),
                                    label: const Text('Approve Results'),
                                    onPressed: () async {
                                      final messenger = ScaffoldMessenger.of(context);
                                      await widget.controller.approveResults(
                                        tournamentId: widget.tournament.id,
                                        eventId: ev.id,
                                        roundId: rd.id,
                                        heatId: h.id,
                                        reviewerId: widget.reviewerId,
                                        reviewerName: widget.reviewerName,
                                      );
                                      widget.onApproved?.call(h.id);
                                      if (mounted) {
                                        setState(() {});
                                        messenger.showSnackBar(
                                          const SnackBar(
                                            content: Text('Official results approved! Ready to announce winners.'),
                                            backgroundColor: TrueLapColors.emeraldVerified,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
