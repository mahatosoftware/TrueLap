import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Reusable health status pill (Online / Connecting / Offline).
class DeviceHealthBadge extends StatelessWidget {
  final DeviceHealthState health;

  const DeviceHealthBadge({super.key, required this.health});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (health) {
      DeviceHealthState.online => ('ONLINE', TrueLapColors.emeraldVerified),
      DeviceHealthState.connecting => ('CONNECTING', TrueLapColors.amberWarning),
      DeviceHealthState.offline => ('OFFLINE', TrueLapColors.falseStartRed),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Section A: Responsive Device Summary Cards.
class DeviceSummaryGrid extends StatelessWidget {
  final int totalRegistered;
  final int activeCount;
  final int offlineCount;
  final int availableRolesCount;
  final bool hasStarterAssigned;

  const DeviceSummaryGrid({
    super.key,
    required this.totalRegistered,
    required this.activeCount,
    required this.offlineCount,
    required this.availableRolesCount,
    required this.hasStarterAssigned,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 900 ? 4 : 2;

    final cards = [
      _SummaryTile(
        label: 'Total Registered',
        value: '$totalRegistered',
        icon: Icons.devices,
        color: TrueLapColors.electricBlue,
      ),
      _SummaryTile(
        label: 'Active (Online)',
        value: '$activeCount',
        icon: Icons.wifi_tethering,
        color: TrueLapColors.emeraldVerified,
      ),
      _SummaryTile(
        label: 'Offline',
        value: '$offlineCount',
        icon: Icons.portable_wifi_off,
        color: offlineCount > 0 ? TrueLapColors.falseStartRed : colorScheme.onSurfaceVariant,
      ),
      _SummaryTile(
        label: 'Available Roles',
        value: '$availableRolesCount',
        subtitle: hasStarterAssigned ? 'Starter Locked' : 'Starter Open',
        icon: Icons.badge,
        color: hasStarterAssigned ? colorScheme.primary : TrueLapColors.amberWarning,
      ),
    ];

    return GridView.count(
      crossAxisCount: crossAxisCount,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: width >= 900 ? 2.4 : 2.1,
      children: cards,
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color color;

  const _SummaryTile({
    required this.label,
    required this.value,
    this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? TrueLapColors.darkCard : colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TrueLapColors.softBorder(context, color)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: TrueLapColors.softTint(context, color),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: colorScheme.onSurface,
                  ),
                ),
                Text(
                  subtitle ?? label,
                  style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Section C: Dedicated Starter Device Singleton Card.
class StarterDeviceSpotlightCard extends StatelessWidget {
  final DeviceRegistration? starter;
  final DateTime now;
  final bool isAdmin;
  final VoidCallback onRegisterStarter;
  final VoidCallback onReplaceStarter;

  const StarterDeviceSpotlightCard({
    super.key,
    required this.starter,
    required this.now,
    required this.isAdmin,
    required this.onRegisterStarter,
    required this.onReplaceStarter,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final s = starter;
    final timeFmt = DateFormat('HH:mm:ss');

    return Card(
      key: const Key('card_starter_spotlight'),
      color: isDark ? TrueLapColors.darkCard : colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: s != null ? TrueLapColors.emeraldVerified : TrueLapColors.amberWarning,
          width: 1.4,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: s == null
            ? Row(
                children: [
                  CircleAvatar(
                    backgroundColor: TrueLapColors.softTint(context, TrueLapColors.amberWarning),
                    child: const Icon(Icons.sports_score, color: TrueLapColors.amberWarning),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Starter Device Not Assigned',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: colorScheme.onSurface),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Singleton role: exactly 1 Starter Device controls T0 timing.',
                          style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    key: const Key('btn_register_starter'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.amberWarning,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.add_circle, size: 16),
                    label: const Text('Register Starter', style: TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: onRegisterStarter,
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: TrueLapColors.emeraldVerified.withValues(alpha: 0.2),
                        child: const Icon(Icons.sports_score, color: TrueLapColors.emeraldVerified),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'ASSIGNED STARTER DEVICE (SINGLETON)',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                                color: TrueLapColors.emeraldVerified,
                              ),
                            ),
                            Text(
                              s.operatorName != null && s.operatorName!.isNotEmpty
                                  ? '${s.operatorName} • ${s.deviceName}'
                                  : s.deviceName,
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: colorScheme.onSurface),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${s.deviceModel} • Last Heartbeat: ${timeFmt.format(s.lastHeartbeatAt)}',
                              style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      DeviceHealthBadge(health: s.healthAt(now)),
                    ],
                  ),
                  if (isAdmin) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        key: const Key('btn_replace_starter'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: TrueLapColors.amberWarning,
                          side: const BorderSide(color: TrueLapColors.amberWarning),
                        ),
                        icon: const Icon(Icons.swap_horiz, size: 16),
                        label: const Text('Replace Starter'),
                        onPressed: onReplaceStarter,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Reusable 5-Role Selector Grid driven by DeviceRoleRegistry & EventDeviceRolePolicy.
class DeviceRoleSelectorGrid extends StatelessWidget {
  final TrackDeviceRole? selectedRole;
  final Map<TrackDeviceRole, int> assignedCounts;
  final EventDeviceRolePolicy policy;
  final ValueChanged<TrackDeviceRole> onSelectRole;

  const DeviceRoleSelectorGrid({
    super.key,
    required this.selectedRole,
    required this.assignedCounts,
    required this.policy,
    required this.onSelectRole,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      children: DeviceRoleRegistry.allRoles.map((spec) {
        final count = assignedCounts[spec.role] ?? 0;
        final maxAllowed = spec.maxAllowed(policy);
        final isFull = maxAllowed != null && count >= maxAllowed;
        final isSelected = selectedRole == spec.role;

        return Card(
          key: Key('role_card_${spec.role.name}'),
          color: isSelected
              ? TrueLapColors.softTint(context, colorScheme.primary)
              : (isDark ? TrueLapColors.darkCard : colorScheme.surface),
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isSelected
                  ? colorScheme.primary
                  : (isFull ? TrueLapColors.softBorder(context, TrueLapColors.falseStartRed) : colorScheme.outlineVariant),
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelectRole(spec.role),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: isSelected
                        ? colorScheme.primary.withValues(alpha: 0.22)
                        : TrueLapColors.softTint(context, colorScheme.primary),
                    child: Icon(
                      spec.icon,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                spec.displayName,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: isFull
                                    ? TrueLapColors.falseStartRed.withValues(alpha: 0.18)
                                    : TrueLapColors.emeraldVerified.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                isFull
                                    ? (spec.isSingleton ? 'ASSIGNED (1/1)' : 'FULL ($count/$maxAllowed)')
                                    : (maxAllowed != null ? 'AVAILABLE ($count/$maxAllowed)' : 'ACTIVE: $count'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isFull ? TrueLapColors.falseStartRed : TrueLapColors.emeraldVerified,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          spec.shortDescription,
                          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Reusable Registered Device Card with Details, Change Role, Disconnect, Remove.
class RegisteredDeviceCard extends StatelessWidget {
  final DeviceRegistration registration;
  final DateTime now;
  final bool isCurrentDevice;
  final bool isAdmin;
  final VoidCallback onViewDetails;
  final VoidCallback onChangeRole;
  final VoidCallback onDisconnect;
  final VoidCallback onRemove;

  const RegisteredDeviceCard({
    super.key,
    required this.registration,
    required this.now,
    required this.isCurrentDevice,
    required this.isAdmin,
    required this.onViewDetails,
    required this.onChangeRole,
    required this.onDisconnect,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final spec = DeviceRoleRegistry.specFor(registration.role);
    final health = registration.healthAt(now);
    final dateFmt = DateFormat('MMM d, HH:mm');
    final personText = (registration.operatorName != null && registration.operatorName!.trim().isNotEmpty)
        ? registration.operatorName!.trim()
        : 'Unassigned Official';

    return Card(
      key: Key('reg_device_card_${registration.deviceId}'),
      color: isDark ? TrueLapColors.darkCard : colorScheme.surface,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isCurrentDevice ? colorScheme.primary.withValues(alpha: 0.6) : colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: TrueLapColors.softTint(context, colorScheme.primary),
                  child: Icon(spec.icon, color: colorScheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$personText • ${spec.displayName}',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: colorScheme.onSurface),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isCurrentDevice)
                            Container(
                              margin: const EdgeInsets.only(left: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: TrueLapColors.softTint(context, colorScheme.primary),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'THIS DEVICE',
                                style: TextStyle(fontSize: 9, color: colorScheme.primary, fontWeight: FontWeight.bold),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${registration.deviceName} (${registration.deviceModel})',
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                DeviceHealthBadge(health: health),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  'Registered: ${dateFmt.format(registration.registeredAt)}',
                  style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                ),
                Text(
                  'Last Active: ${dateFmt.format(registration.lastHeartbeatAt)}',
                  style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                ),
                Text(
                  'v${registration.appVersion}',
                  style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                ),
                if (registration.raceId != null)
                  Text(
                    'Race: ${registration.raceId}',
                    style: TextStyle(fontSize: 11, color: colorScheme.primary),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              runSpacing: 2,
              children: [
                TextButton.icon(
                  key: Key('btn_details_${registration.deviceId}'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  icon: const Icon(Icons.info_outline, size: 15),
                  label: const Text('Details', style: TextStyle(fontSize: 11)),
                  onPressed: onViewDetails,
                ),
                if (isAdmin) ...[
                  TextButton.icon(
                    key: Key('btn_change_role_${registration.deviceId}'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                    icon: const Icon(Icons.swap_horiz, size: 15),
                    label: const Text('Change Role', style: TextStyle(fontSize: 11)),
                    onPressed: onChangeRole,
                  ),
                  TextButton.icon(
                    key: Key('btn_disconnect_${registration.deviceId}'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                    icon: const Icon(Icons.link_off, size: 15, color: TrueLapColors.amberWarning),
                    label: const Text('Disconnect', style: TextStyle(fontSize: 11, color: TrueLapColors.amberWarning)),
                    onPressed: onDisconnect,
                  ),
                  TextButton.icon(
                    key: Key('btn_remove_reg_${registration.deviceId}'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 15, color: TrueLapColors.falseStartRed),
                    label: const Text('Remove', style: TextStyle(fontSize: 11, color: TrueLapColors.falseStartRed)),
                    onPressed: onRemove,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
