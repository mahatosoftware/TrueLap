import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:truelap/core/services/organization_group_service.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';

/// Dialog for joining an Organization by scanning its QR code or entering its
/// Organization ID / Join Code / Invite Link.
class JoinOrganizationQrDialog extends StatefulWidget {
  final LiveCameraService? liveCameraService;

  const JoinOrganizationQrDialog({
    super.key,
    this.liveCameraService,
  });

  static Future<String?> show(
    BuildContext context, {
    LiveCameraService? liveCameraService,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => JoinOrganizationQrDialog(
        liveCameraService: liveCameraService,
      ),
    );
  }

  @override
  State<JoinOrganizationQrDialog> createState() =>
      _JoinOrganizationQrDialogState();
}

class _JoinOrganizationQrDialogState extends State<JoinOrganizationQrDialog>
    with WidgetsBindingObserver {
  late final LiveCameraService _cameraService;
  final _codeCtrl = TextEditingController();
  bool _cameraReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cameraService = widget.liveCameraService ?? LiveCameraService();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      await _cameraService.initialize();
      if (mounted && _cameraService.isInitialized) {
        setState(() => _cameraReady = true);
      }
    } catch (_) {
      // Headless / desktop / permission-denied fallback uses manual/paste entry
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      if (_cameraService.isInitialized) {
        _cameraService.dispose();
        if (mounted) setState(() => _cameraReady = false);
      }
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _codeCtrl.dispose();
    if (widget.liveCameraService == null) {
      _cameraService.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = OrganizationGroupService.parseJoinPayload(_codeCtrl.text);
    final previewLabel = parsed.orgId ?? parsed.code;

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.qr_code_scanner, color: TrueLapColors.cyanAccent),
          SizedBox(width: 8),
          Expanded(child: Text('Join Organization via QR')),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 150,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: TrueLapColors.cyanAccent.withValues(alpha: 0.5)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _cameraReady && _cameraService.controller != null
                    ? CameraPreview(_cameraService.controller!)
                    : const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.qr_code_scanner, size: 42, color: TrueLapColors.cyanAccent),
                            SizedBox(height: 8),
                            Text(
                              'Align Organization QR Code or paste link below',
                              style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('field_qr_org_payload'),
                controller: _codeCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'QR Payload, Org ID, or Join Code',
                  hintText: 'truelap://org/join?... or ABC1234 or org_...',
                  border: OutlineInputBorder(),
                ),
              ),
              if (previewLabel != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Detected: $previewLabel',
                  style: const TextStyle(
                    color: TrueLapColors.emeraldVerified,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          key: const Key('btn_confirm_qr_join_org'),
          style: ElevatedButton.styleFrom(
            backgroundColor: TrueLapColors.emeraldVerified,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.login, size: 16),
          label: const Text('Join Organization'),
          onPressed: () {
            final raw = _codeCtrl.text.trim();
            if (raw.isEmpty) return;
            Navigator.of(context).pop(raw);
          },
        ),
      ],
    );
  }
}
