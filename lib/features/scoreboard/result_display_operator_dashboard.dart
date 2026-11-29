import 'package:flutter/material.dart';
import 'package:truelap/core/models/display_queue_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/result_display_queue_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/scoreboard/scoreboard_tv_screen.dart';

class ResultDisplayOperatorDashboard extends StatefulWidget {
  final Event event;
  final String currentOperatorId;
  final String currentOperatorName;
  final ResultDisplayQueueService queueService;
  final List<OfficialResult> approvedResults;
  final List<Team> teams;
  final List<Map<String, String>> availableDisplays;

  const ResultDisplayOperatorDashboard({
    super.key,
    required this.event,
    required this.currentOperatorId,
    required this.currentOperatorName,
    required this.queueService,
    this.approvedResults = const [],
    this.teams = const [],
    this.availableDisplays = const [
      {'id': 'disp_stadium_main', 'name': 'Main Stadium LED'},
      {'id': 'disp_secondary_track', 'name': 'Finish Line Scoreboard'},
      {'id': 'disp_vip_lounge', 'name': 'VIP Lounge TV'},
    ],
  });

  @override
  State<ResultDisplayOperatorDashboard> createState() => _ResultDisplayOperatorDashboardState();
}

class _ResultDisplayOperatorDashboardState extends State<ResultDisplayOperatorDashboard> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedCategoryFilter = 'ALL';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.queueService,
      builder: (context, _) {
        final allItems = widget.queueService.currentItems;
        final pendingItems = allItems.where((i) => i.status == QueueItemStatus.pending).toList();
        final readyItems = allItems.where((i) => i.status == QueueItemStatus.ready || i.status == QueueItemStatus.claimed).toList();
        final displayingItems = allItems.where((i) => i.status == QueueItemStatus.displaying).toList();
        final completedItems = allItems.where((i) => i.status == QueueItemStatus.completed).toList();
        final holdOrFailedItems = allItems.where((i) => i.status == QueueItemStatus.onHold || i.status == QueueItemStatus.failed).toList();

        final categories = {'ALL', ...allItems.map((i) => i.categoryName)};

        return Scaffold(
          backgroundColor: TrueLapColors.darkBackground,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${widget.event.name} — Result Display Queue', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('Operator: ${widget.currentOperatorName} • Connected Displays: ${widget.availableDisplays.length}', style: const TextStyle(fontSize: 12, color: TrueLapColors.textMuted)),
              ],
            ),
            bottom: TabBar(
              controller: _tabController,
              isScrollable: true,
              indicatorColor: TrueLapColors.cyanAccent,
              tabs: [
                Tab(text: 'Pending (${pendingItems.length})'),
                Tab(text: 'Ready / Claimed (${readyItems.length})'),
                Tab(
                  child: Row(
                    children: [
                      if (displayingItems.isNotEmpty)
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                        ),
                      Text('Displaying (${displayingItems.length})'),
                    ],
                  ),
                ),
                Tab(text: 'Completed (${completedItems.length})'),
                Tab(text: 'On Hold / Failed (${holdOrFailedItems.length})'),
              ],
            ),
          ),
          body: SafeArea(
            top: false,
            child: Column(
            children: [
              // Metric counters
              _buildMetricsBar(pendingItems.length, displayingItems.length, completedItems.length, holdOrFailedItems.length),

              // Filter Header
              _buildFilterBar(categories),

              // Tab views
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildQueueList(pendingItems, 'No pending results in queue.'),
                    _buildQueueList(readyItems, 'No claimed or prepared results.'),
                    _buildQueueList(displayingItems, 'No result is currently being broadcast.', isDisplayingTab: true),
                    _buildQueueList(completedItems, 'No completed results in history yet.'),
                    _buildQueueList(holdOrFailedItems, 'No items on hold or failed.'),
                  ],
                ),
              ),
            ],
          ),
          ),
        );
      },
    );
  }

  Widget _buildMetricsBar(int pending, int displaying, int completed, int hold) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: TrueLapColors.darkSurface,
      child: Row(
        children: [
          _buildMetricPill('PENDING', '$pending', TrueLapColors.amberWarning),
          const SizedBox(width: 8),
          _buildMetricPill('ON AIR', '$displaying', Colors.redAccent, isPulsing: displaying > 0),
          const SizedBox(width: 8),
          _buildMetricPill('COMPLETED', '$completed', TrueLapColors.emeraldVerified),
          const SizedBox(width: 8),
          _buildMetricPill('ON HOLD', '$hold', TrueLapColors.textMuted),
        ],
      ),
    );
  }

  Widget _buildMetricPill(String label, String value, Color color, {bool isPulsing = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color, width: isPulsing ? 2 : 1),
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.8, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar(Set<String> categories) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFF0F172A),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search race, heat, winner, or bib...',
                prefixIcon: const Icon(Icons.search, size: 20, color: TrueLapColors.textMuted),
                filled: true,
                fillColor: TrueLapColors.darkCard,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          const SizedBox(width: 12),
          DropdownButton<String>(
            value: _selectedCategoryFilter,
            dropdownColor: TrueLapColors.darkCard,
            underline: const SizedBox.shrink(),
            items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedCategoryFilter = val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildQueueList(List<ResultDisplayQueueItem> items, String emptyMessage, {bool isDisplayingTab = false}) {
    final filtered = items.where((item) {
      final matchesCat = _selectedCategoryFilter == 'ALL' || item.categoryName == _selectedCategoryFilter;
      final q = _searchQuery.toLowerCase();
      final matchesQuery = q.isEmpty ||
          item.raceName.toLowerCase().contains(q) ||
          item.categoryName.toLowerCase().contains(q) ||
          (item.winnerName?.toLowerCase().contains(q) ?? false) ||
          (item.winnerBib?.contains(q) ?? false);
      return matchesCat && matchesQuery;
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.inbox, size: 48, color: TrueLapColors.textMuted),
            const SizedBox(height: 12),
            Text(emptyMessage, style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 15)),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: filtered.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = filtered[index];
        return _buildQueueCard(item, isDisplayingTab);
      },
    );
  }

  Widget _buildQueueCard(ResultDisplayQueueItem item, bool isDisplayingTab) {
    Color priorityColor = TrueLapColors.textMuted;
    if (item.priority == QueuePriority.critical) {
      priorityColor = Colors.redAccent;
    } else if (item.priority == QueuePriority.high) {
      priorityColor = Colors.orangeAccent;
    } else if (item.priority == QueuePriority.normal) {
      priorityColor = TrueLapColors.cyanAccent;
    }

    final isDisplaying = item.status == QueueItemStatus.displaying;
    final waitMinutes = DateTime.now().difference(item.submittedAt).inMinutes;

    return Container(
      decoration: BoxDecoration(
        color: TrueLapColors.darkSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDisplaying ? Colors.redAccent : TrueLapColors.cardBorder,
          width: isDisplaying ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top status & priority bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isDisplaying ? Colors.redAccent.withValues(alpha: 0.15) : TrueLapColors.darkCard,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: priorityColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: priorityColor),
                      ),
                      child: Text(
                        item.priority.name.toUpperCase(),
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: priorityColor),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${item.categoryName} • ${item.raceName} (Heat ${item.heatNumber})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                    ),
                  ],
                ),
                Text('Waiting: ${waitMinutes}m', style: const TextStyle(fontSize: 12, color: TrueLapColors.textMuted)),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Winner info row
                if (item.winnerName != null) ...[
                  Row(
                    children: [
                      const Icon(Icons.emoji_events, size: 20, color: TrueLapColors.goldMedal),
                      const SizedBox(width: 8),
                      Text(
                        '1st Place: #${item.winnerBib} ${item.winnerName}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
                      ),
                      const Spacer(),
                      if (item.winnerTimeFormatted != null)
                        Text(
                          item.winnerTimeFormatted!,
                          style: const TextStyle(fontWeight: FontWeight.bold, color: TrueLapColors.cyanAccent, fontSize: 16),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],

                // Claim / Display target info
                Row(
                  children: [
                    if (item.claimedByName != null)
                      Text('Claimed by: ${item.claimedByName}', style: const TextStyle(fontSize: 12, color: TrueLapColors.textMuted))
                    else
                      const Text('Status: Unclaimed', style: TextStyle(fontSize: 12, color: TrueLapColors.textMuted)),
                    const Spacer(),
                    Text('Template: ${item.selectedTemplate.name}', style: const TextStyle(fontSize: 12, color: TrueLapColors.textMuted)),
                  ],
                ),
                const SizedBox(height: 14),

                // Operator Action Buttons
                _buildActionButtons(item),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(ResultDisplayQueueItem item) {
    switch (item.status) {
      case QueueItemStatus.pending:
        return Row(
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.electricBlue),
              icon: const Icon(Icons.front_hand, size: 16),
              label: const Text('Claim Result'),
              onPressed: () => widget.queueService.claimQueueItem(
                queueItemId: item.queueItemId,
                operatorUserId: widget.currentOperatorId,
                operatorName: widget.currentOperatorName,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              child: const Text('Review & Preview'),
              onPressed: () => _showReviewAndPrepareDialog(item),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Put on Hold',
              icon: const Icon(Icons.pause_circle_outline, color: TrueLapColors.textMuted),
              onPressed: () => widget.queueService.holdQueueItem(
                queueItemId: item.queueItemId,
                operatorUserId: widget.currentOperatorId,
                reason: 'Operator scheduled for later broadcast',
              ),
            ),
          ],
        );

      case QueueItemStatus.claimed:
      case QueueItemStatus.ready:
        return Row(
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
              icon: const Icon(Icons.podcasts, size: 18),
              label: const Text('Broadcast Result (Display)'),
              onPressed: () => widget.queueService.displayQueueItem(
                queueItemId: item.queueItemId,
                operatorUserId: widget.currentOperatorId,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.tune, size: 16),
              label: const Text('Prepare / Change Template'),
              onPressed: () => _showReviewAndPrepareDialog(item),
            ),
            const Spacer(),
            TextButton(
              child: const Text('Release Claim', style: TextStyle(color: TrueLapColors.textMuted)),
              onPressed: () => widget.queueService.releaseQueueItem(
                queueItemId: item.queueItemId,
                operatorUserId: widget.currentOperatorId,
              ),
            ),
          ],
        );

      case QueueItemStatus.displaying:
        return Row(
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              ),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Mark as Completed', style: TextStyle(fontWeight: FontWeight.bold)),
              onPressed: () => _showMarkCompletedConfirmation(item),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.tv, size: 16),
              label: const Text('Live Monitor'),
              onPressed: () => _openLiveMonitor(item),
            ),
            const Spacer(),
            OutlinedButton(
              child: const Text('Pause (Hold)'),
              onPressed: () => widget.queueService.holdQueueItem(
                queueItemId: item.queueItemId,
                operatorUserId: widget.currentOperatorId,
                reason: 'Paused during live broadcast',
              ),
            ),
          ],
        );

      case QueueItemStatus.onHold:
      case QueueItemStatus.failed:
        return Row(
          children: [
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.cyanAccent, foregroundColor: Colors.black),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('Resume to Ready'),
              onPressed: () => widget.queueService.resumeQueueItem(
                queueItemId: item.queueItemId,
                operatorUserId: widget.currentOperatorId,
              ),
            ),
            const SizedBox(width: 8),
            Text('Hold reason: ${item.holdReason ?? item.failureReason ?? "None"}', style: const TextStyle(fontSize: 12, color: TrueLapColors.textMuted)),
          ],
        );

      case QueueItemStatus.completed:
        return Row(
          children: [
            const Icon(Icons.verified, color: TrueLapColors.emeraldVerified, size: 18),
            const SizedBox(width: 6),
            Text(
              'Completed by ${item.completedBy ?? "Operator"} at ${item.completedAt?.toString().substring(11, 16) ?? ""}',
              style: const TextStyle(color: TrueLapColors.emeraldVerified, fontSize: 13, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            OutlinedButton(
              child: const Text('Inspect Delivery History'),
              onPressed: () => _showHistoryDetails(item),
            ),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  void _showReviewAndPrepareDialog(ResultDisplayQueueItem item) {
    ResultDisplayTemplate selectedTemplate = item.selectedTemplate;
    final List<String> selectedDisplays = List.from(item.targetDisplayIds.isEmpty
        ? widget.availableDisplays.map((d) => d['id']!)
        : item.targetDisplayIds);

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: TrueLapColors.darkSurface,
          title: Text('Prepare Result — ${item.categoryName} ${item.raceName}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('1. SELECT PRESENTATION TEMPLATE:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: TrueLapColors.cyanAccent)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<ResultDisplayTemplate>(
                    initialValue: selectedTemplate,
                    decoration: const InputDecoration(filled: true, fillColor: TrueLapColors.darkCard, border: OutlineInputBorder()),
                    items: ResultDisplayTemplate.values.map((t) => DropdownMenuItem(value: t, child: Text(t.name))).toList(),
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedTemplate = val);
                    },
                  ),
                  const SizedBox(height: 18),
                  const Text('2. TARGET DISPLAY SCREENS:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: TrueLapColors.cyanAccent)),
                  const SizedBox(height: 8),
                  ...widget.availableDisplays.map((disp) {
                    final isChecked = selectedDisplays.contains(disp['id']!);
                    return CheckboxListTile(
                      dense: true,
                      title: Text(disp['name']!, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('ID: ${disp['id']}', style: const TextStyle(fontSize: 11, color: TrueLapColors.textMuted)),
                      value: isChecked,
                      activeColor: TrueLapColors.cyanAccent,
                      checkColor: Colors.black,
                      onChanged: (val) {
                        setDialogState(() {
                          if (val == true) {
                            selectedDisplays.add(disp['id']!);
                          } else {
                            selectedDisplays.remove(disp['id']!);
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
                await widget.queueService.prepareQueueItem(
                  queueItemId: item.queueItemId,
                  template: selectedTemplate,
                  targetDisplayIds: selectedDisplays,
                  operatorUserId: widget.currentOperatorId,
                );
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              },
              child: const Text('Save & Set to Ready'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMarkCompletedConfirmation(ResultDisplayQueueItem item) {
    final deliveries = widget.queueService.getDeviceDeliveries(item.queueItemId);
    final hasExceptions = deliveries.any((d) => d.hasException || d.status == DeviceDeliveryStatus.pending);

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        title: const Text('Confirm Display Task Completion'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to mark "${item.raceName} (Heat ${item.heatNumber})" as completed?'),
            const SizedBox(height: 12),
            const Text('TARGET SCREEN RENDERING STATUS:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: TrueLapColors.textMuted)),
            const SizedBox(height: 8),
            ...deliveries.map((d) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                child: Row(
                  children: [
                    Icon(
                      d.isRenderConfirmed ? Icons.check_circle : Icons.warning_amber,
                      color: d.isRenderConfirmed ? TrueLapColors.emeraldVerified : Colors.orangeAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(d.deviceName, style: const TextStyle(fontSize: 13))),
                    Text(d.status.name.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: d.isRenderConfirmed ? TrueLapColors.emeraldVerified : Colors.orangeAccent)),
                  ],
                ),
              );
            }),
            if (hasExceptions) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.orangeAccent.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                child: const Text('Warning: One or more target screens did not confirm rendering. You must explicitly acknowledge this delivery exception to complete.', style: TextStyle(fontSize: 12, color: Colors.orangeAccent)),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Keep Displaying')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.emeraldVerified),
            onPressed: () async {
              try {
                await widget.queueService.markQueueItemCompleted(
                  queueItemId: item.queueItemId,
                  operatorUserId: widget.currentOperatorId,
                  acknowledgeExceptions: true,
                );
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              } catch (e) {
                debugPrint('Error completing display: $e');
              }
            },
            child: const Text('Confirm & Complete'),
          ),
        ],
      ),
    );
  }

  void _openLiveMonitor(ResultDisplayQueueItem item) {
    // Find matching official result for this heat
    final officialRes = widget.approvedResults.where((r) => r.id == item.resultId || r.heatId == item.heatId).firstOrNull;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScoreboardTvScreen(
          event: widget.event,
          race: Race(id: item.raceId, eventId: item.eventId, sportType: 'ATHLETICS', category: item.categoryName, discipline: item.raceName, distanceMeters: 100),
          heat: Heat(id: item.heatId, raceId: item.raceId, heatNumber: item.heatNumber, lanes: const []),
          rankings: officialRes?.rankings ?? const [],
          teams: widget.teams,
          screenMode: DisplayScreenMode.heatResults,
        ),
      ),
    );
  }

  void _showHistoryDetails(ResultDisplayQueueItem item) {
    final history = widget.queueService.getHistory(item.queueItemId);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrueLapColors.darkSurface,
        title: Text('Transition History — ${item.raceName}'),
        content: SizedBox(
          width: 480,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: history.length,
            separatorBuilder: (_, _) => const Divider(color: TrueLapColors.cardBorder),
            itemBuilder: (ctx, i) {
              final h = history[i];
              return ListTile(
                dense: true,
                title: Text('${h.fromStatus.name} → ${h.toStatus.name}', style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${h.actorName} • ${h.timestamp.toString().substring(11, 19)}\n${h.notes ?? ""}'),
              );
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }
}
