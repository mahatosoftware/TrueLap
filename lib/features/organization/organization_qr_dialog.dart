import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/organization_group_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// Displays an Organization's ID, permanent Join Code, and scannable QR Code,
/// with clipboard copy and disposable one-time invite code generation.
Future<void> showOrganizationQrDialog(
  BuildContext context, {
  required Organization organization,
  required OrganizationGroupService groupService,
  ValueChanged<Organization>? onOrganizationUpdated,
}) async {
  var currentOrg = organization;
  String? activeOneTimeCode;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        final qrData = activeOneTimeCode != null
            ? 'truelap://org/join?orgId=${currentOrg.id}&code=$activeOneTimeCode&name=${Uri.encodeComponent(currentOrg.name)}'
            : currentOrg.qrPayload;

        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.qr_code_2, color: TrueLapColors.cyanAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  currentOrg.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: QrImageView(
                      key: const Key('org_qr_image'),
                      data: qrData,
                      version: QrVersions.auto,
                      size: 190,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Org ID: ${currentOrg.id}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: TrueLapColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    activeOneTimeCode != null
                        ? 'One-Time Code: $activeOneTimeCode'
                        : 'Join Code: ${currentOrg.effectiveJoinCode}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                      color: TrueLapColors.cyanAccent,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('btn_copy_org_id'),
                        icon: const Icon(Icons.copy, size: 15),
                        label: const Text('Copy ID'),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: currentOrg.id));
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('Organization ID copied.')),
                          );
                        },
                      ),
                      OutlinedButton.icon(
                        key: const Key('btn_copy_org_qr_link'),
                        icon: const Icon(Icons.link, size: 15),
                        label: const Text('Copy QR Link'),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: qrData));
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('Organization invite link copied.')),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    key: const Key('btn_generate_one_time_org_code'),
                    icon: const Icon(Icons.confirmation_number_outlined, size: 16),
                    label: const Text('Generate Single-Use Invite Code'),
                    onPressed: () async {
                      final res = await groupService.generateOneTimeInviteCode(currentOrg);
                      setDialogState(() {
                        currentOrg = res.organization;
                        activeOneTimeCode = res.code;
                      });
                      onOrganizationUpdated?.call(res.organization);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    ),
  );
}
