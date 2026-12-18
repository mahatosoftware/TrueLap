import 'package:flutter/material.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Feature visual identities mapped to the centralized TrueLap color palette.
enum TrueLapFeature {
  tournamentManagement,
  raceManagement,
  liveRaceTiming,
  starterConsole,
  finishLineRecording,
  chiefJudgeConsole,
  leaderboardResults,
  participantsAthletes,
  teamsOrganizations,
  raceHeats,
  devicesEquipment,
  reportsAnalytics,
}

extension TrueLapFeatureIdentity on TrueLapFeature {
  Color get accent {
    switch (this) {
      case TrueLapFeature.tournamentManagement:
        return TrueLapColors.primaryBlue;
      case TrueLapFeature.raceManagement:
        return TrueLapColors.purple;
      case TrueLapFeature.liveRaceTiming:
        return TrueLapColors.freshGreen;
      case TrueLapFeature.starterConsole:
        return TrueLapColors.accentOrange;
      case TrueLapFeature.finishLineRecording:
        return TrueLapColors.pink;
      case TrueLapFeature.chiefJudgeConsole:
        return TrueLapColors.deepTeal;
      case TrueLapFeature.leaderboardResults:
        return TrueLapColors.skyBlue;
      case TrueLapFeature.participantsAthletes:
        return TrueLapColors.indigo;
      case TrueLapFeature.teamsOrganizations:
        return TrueLapColors.secondaryTeal;
      case TrueLapFeature.raceHeats:
        return TrueLapColors.warmYellow;
      case TrueLapFeature.devicesEquipment:
        return TrueLapColors.blueGrey;
      case TrueLapFeature.reportsAnalytics:
        return TrueLapColors.deepPurple;
    }
  }

  Color get lightPastel {
    switch (this) {
      case TrueLapFeature.tournamentManagement:
        return TrueLapColors.pastelBlue;
      case TrueLapFeature.raceManagement:
        return TrueLapColors.pastelPurple;
      case TrueLapFeature.liveRaceTiming:
        return TrueLapColors.pastelGreen;
      case TrueLapFeature.starterConsole:
        return TrueLapColors.pastelOrange;
      case TrueLapFeature.finishLineRecording:
        return TrueLapColors.pastelPink;
      case TrueLapFeature.chiefJudgeConsole:
        return TrueLapColors.pastelDeepTeal;
      case TrueLapFeature.leaderboardResults:
        return TrueLapColors.pastelSkyBlue;
      case TrueLapFeature.participantsAthletes:
        return TrueLapColors.pastelIndigo;
      case TrueLapFeature.teamsOrganizations:
        return TrueLapColors.pastelTeal;
      case TrueLapFeature.raceHeats:
        return TrueLapColors.pastelYellow;
      case TrueLapFeature.devicesEquipment:
        return TrueLapColors.pastelBlueGrey;
      case TrueLapFeature.reportsAnalytics:
        return TrueLapColors.pastelDeepPurple;
    }
  }

  Color pastelBackground(BuildContext context) {
    return TrueLapColors.softTint(context, accent, lightPastel: lightPastel);
  }

  Color borderColor(BuildContext context) {
    return TrueLapColors.softBorder(context, accent);
  }

  IconData get icon {
    switch (this) {
      case TrueLapFeature.tournamentManagement:
        return Icons.emoji_events_rounded;
      case TrueLapFeature.raceManagement:
        return Icons.directions_run_rounded;
      case TrueLapFeature.liveRaceTiming:
        return Icons.timer_rounded;
      case TrueLapFeature.starterConsole:
        return Icons.campaign_rounded;
      case TrueLapFeature.finishLineRecording:
        return Icons.photo_camera_rounded;
      case TrueLapFeature.chiefJudgeConsole:
        return Icons.gavel_rounded;
      case TrueLapFeature.leaderboardResults:
        return Icons.leaderboard_rounded;
      case TrueLapFeature.participantsAthletes:
        return Icons.groups_rounded;
      case TrueLapFeature.teamsOrganizations:
        return Icons.business_rounded;
      case TrueLapFeature.raceHeats:
        return Icons.view_week_rounded;
      case TrueLapFeature.devicesEquipment:
        return Icons.devices_other_rounded;
      case TrueLapFeature.reportsAnalytics:
        return Icons.analytics_rounded;
    }
  }
}

/// Soft pastel icon badge used across cards, headers, and quick actions.
class PastelIconBadge extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final Color? lightPastel;
  final double size;
  final double iconSize;

  const PastelIconBadge({
    super.key,
    required this.icon,
    required this.accent,
    this.lightPastel,
    this.size = 42,
    this.iconSize = 22,
  });

  factory PastelIconBadge.feature({
    Key? key,
    required TrueLapFeature feature,
    double size = 42,
    double iconSize = 22,
  }) {
    return PastelIconBadge(
      key: key,
      icon: feature.icon,
      accent: feature.accent,
      lightPastel: feature.lightPastel,
      size: size,
      iconSize: iconSize,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = TrueLapColors.softTint(context, accent, lightPastel: lightPastel);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
        border: Border.all(color: TrueLapColors.softBorder(context, accent)),
      ),
      child: Icon(icon, color: accent, size: iconSize),
    );
  }
}

/// Consistent pill status badge with semantic colors (red reserved for warnings/DSQ/critical).
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = TrueLapColors.softTint(context, color);
    final border = TrueLapColors.softBorder(context, color);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 11 : 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Visually distinct Role Chip with icon and soft pastel tint.
class RoleChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;

  const RoleChip({
    super.key,
    required this.label,
    required this.color,
    required this.icon,
  });

  factory RoleChip.fromRoleName(String roleName, {Key? key}) {
    final lower = roleName.toLowerCase();
    if (lower.contains('organization owner') || lower.contains('org owner')) {
      return RoleChip(
        key: key,
        label: roleName,
        color: TrueLapColors.secondaryTeal,
        icon: Icons.admin_panel_settings_rounded,
      );
    }
    if (lower.contains('tournament owner') || lower.contains('owner')) {
      return RoleChip(
        key: key,
        label: roleName,
        color: TrueLapColors.primaryBlue,
        icon: Icons.emoji_events_rounded,
      );
    }
    if (lower.contains('starter')) {
      return RoleChip(
        key: key,
        label: roleName,
        color: TrueLapColors.accentOrange,
        icon: Icons.campaign_rounded,
      );
    }
    if (lower.contains('finish')) {
      return RoleChip(
        key: key,
        label: roleName,
        color: TrueLapColors.pink,
        icon: Icons.photo_camera_rounded,
      );
    }
    if (lower.contains('chief judge') || lower.contains('judge') || lower.contains('referee')) {
      return RoleChip(
        key: key,
        label: roleName,
        color: TrueLapColors.deepTeal,
        icon: Icons.gavel_rounded,
      );
    }
    return RoleChip(
      key: key,
      label: roleName,
      color: TrueLapColors.blueGrey,
      icon: Icons.visibility_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StatusBadge(label: label, color: color, icon: icon, compact: true);
  }
}

/// Soft pastel surface card with optional gradient tint and subtle shadow.
class PastelFeatureCard extends StatelessWidget {
  final Widget child;
  final TrueLapFeature? feature;
  final Color? accentColor;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const PastelFeatureCard({
    super.key,
    required this.child,
    this.feature,
    this.accentColor,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? feature?.accent ?? TrueLapColors.primaryBlue;
    final surface = isDark ? TrueLapColors.darkCard : TrueLapColors.surface;
    final tint = TrueLapColors.softTint(
      context,
      accent,
      lightPastel: feature?.lightPastel,
    );

    final card = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            surface,
            Color.lerp(surface, tint, isDark ? 0.5 : 0.75) ?? surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
        border: Border.all(
          color: isDark
              ? TrueLapColors.cardBorder
              : accent.withValues(alpha: 0.18),
        ),
        boxShadow: TrueLapTokens.softShadow(context, tint: accent),
      ),
      child: Padding(padding: padding, child: child),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
        child: card,
      ),
    );
  }
}

/// Colorful quick-action tile for dashboards and workspaces.
class QuickActionTile extends StatelessWidget {
  final String label;
  final String? subtitle;
  final IconData icon;
  final Color accent;
  final Color? lightPastel;
  final VoidCallback onTap;

  const QuickActionTile({
    super.key,
    required this.label,
    this.subtitle,
    required this.icon,
    required this.accent,
    this.lightPastel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = TrueLapColors.softTint(context, accent, lightPastel: lightPastel);
    final border = TrueLapColors.softBorder(context, accent);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: isDark ? TrueLapColors.darkCard : TrueLapColors.surface,
            borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
            border: Border.all(color: border),
            boxShadow: TrueLapTokens.softShadow(context, tint: accent),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Clean sports metric summary card for dashboards and analytics.
class MetricSummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final Color? lightPastel;

  const MetricSummaryCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.lightPastel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = TrueLapColors.softTint(context, accent, lightPastel: lightPastel);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? TrueLapColors.darkCard : TrueLapColors.surface,
        borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
        border: Border.all(
          color: isDark ? TrueLapColors.cardBorder : TrueLapColors.divider,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(TrueLapTokens.radiusMd),
            ),
            child: Icon(icon, color: accent, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// High-contrast digital timing display with tabular numerals.
class DigitalTimingDisplay extends StatelessWidget {
  final String formattedTime;
  final String? label;
  final bool isLive;
  final double fontSize;
  final Color? accentColor;

  const DigitalTimingDisplay({
    super.key,
    required this.formattedTime,
    this.label,
    this.isLive = false,
    this.fontSize = 36,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeAccent = accentColor ??
        (isLive ? TrueLapColors.freshGreen : TrueLapColors.primaryBlue);
    final bgColor = isDark
        ? TrueLapColors.darkBackground
        : TrueLapColors.deepNavy;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(TrueLapTokens.radiusLg),
        border: Border.all(
          color: isLive
              ? TrueLapColors.freshGreen.withValues(alpha: 0.7)
              : activeAccent.withValues(alpha: 0.35),
          width: isLive ? 1.5 : 1,
        ),
        boxShadow: isLive
            ? [
                BoxShadow(
                  color: TrueLapColors.freshGreen.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null)
            Row(
              children: [
                if (isLive) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: TrueLapColors.freshGreen,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label!,
                  style: TextStyle(
                    color: isLive
                        ? TrueLapColors.freshGreen
                        : TrueLapColors.skyBlue,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          if (label != null) const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formattedTime,
              style: TrueLapTheme.timingDisplay(
                fontSize: fontSize,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Visualizes the existing backend RaceLifecycleState without adding new transitions.
class RaceLifecycleStepper extends StatelessWidget {
  final RaceLifecycleState currentState;

  const RaceLifecycleStepper({
    super.key,
    required this.currentState,
  });

  static const List<({RaceLifecycleState state, String label})> _stages = [
    (state: RaceLifecycleState.draft, label: 'Draft'),
    (state: RaceLifecycleState.scheduled, label: 'Scheduled'),
    (state: RaceLifecycleState.ready, label: 'Ready'),
    (state: RaceLifecycleState.countdown, label: 'Starting'),
    (state: RaceLifecycleState.inProgress, label: 'Running'),
    (state: RaceLifecycleState.finished, label: 'Finish'),
    (state: RaceLifecycleState.evidenceReview, label: 'Review'),
    (state: RaceLifecycleState.approved, label: 'Completed'),
  ];

  int _activeIndex() {
    switch (currentState) {
      case RaceLifecycleState.draft:
        return 0;
      case RaceLifecycleState.scheduled:
      case RaceLifecycleState.deviceCheck:
        return 1;
      case RaceLifecycleState.ready:
        return 2;
      case RaceLifecycleState.countdown:
      case RaceLifecycleState.started:
        return 3;
      case RaceLifecycleState.inProgress:
        return 4;
      case RaceLifecycleState.finished:
        return 5;
      case RaceLifecycleState.evidenceReview:
      case RaceLifecycleState.provisionalResults:
      case RaceLifecycleState.judging:
      case RaceLifecycleState.underDispute:
      case RaceLifecycleState.restartPending:
      case RaceLifecycleState.aborted:
      case RaceLifecycleState.cancelled:
        return 6;
      case RaceLifecycleState.approved:
      case RaceLifecycleState.published:
      case RaceLifecycleState.amended:
        return 7;
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeIdx = _activeIndex();
    final isCritical = currentState == RaceLifecycleState.aborted ||
        currentState == RaceLifecycleState.cancelled ||
        currentState == RaceLifecycleState.restartPending ||
        currentState == RaceLifecycleState.underDispute;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(_stages.length, (i) {
          final stage = _stages[i];
          final isDone = i < activeIdx;
          final isCurrent = i == activeIdx;
          final Color color;
          if (isCurrent && isCritical) {
            color = TrueLapColors.warningRed;
          } else if (isCurrent) {
            color = currentState == RaceLifecycleState.inProgress
                ? TrueLapColors.freshGreen
                : TrueLapColors.primaryBlue;
          } else if (isDone) {
            color = TrueLapColors.secondaryTeal;
          } else {
            color = isDark
                ? TrueLapColors.textMuted.withValues(alpha: 0.4)
                : TrueLapColors.secondaryText.withValues(alpha: 0.45);
          }

          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isCurrent
                      ? TrueLapColors.softTint(context, color)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(TrueLapTokens.radiusPill),
                  border: Border.all(
                    color: isCurrent
                        ? color
                        : (isDone
                            ? color.withValues(alpha: 0.5)
                            : Colors.transparent),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isDone
                          ? Icons.check_circle_rounded
                          : (isCurrent
                              ? Icons.radio_button_checked_rounded
                              : Icons.circle_outlined),
                      size: 13,
                      color: color,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isCurrent && isCritical
                          ? currentState.name.toUpperCase()
                          : stage.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                        color: isCurrent || isDone
                            ? (isDark ? TrueLapColors.textWhite : TrueLapColors.primaryText)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (i < _stages.length - 1)
                Container(
                  width: 12,
                  height: 1.5,
                  color: isDone
                      ? TrueLapColors.secondaryTeal.withValues(alpha: 0.6)
                      : theme.dividerColor,
                ),
            ],
          );
        }),
      ),
    );
  }
}

/// Friendly sports-themed empty state with pastel icon badge and optional CTA.
class TrueLapEmptyState extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final Color? lightPastel;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;

  const TrueLapEmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.accent = TrueLapColors.primaryBlue,
    this.lightPastel,
    this.actionLabel,
    this.onAction,
    this.actionKey,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = TrueLapColors.softTint(context, accent, lightPastel: lightPastel);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: bg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: TrueLapColors.softBorder(context, accent),
                    width: 1.5,
                  ),
                ),
                child: Icon(icon, size: 34, color: accent),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  key: actionKey,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(actionLabel!),
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
