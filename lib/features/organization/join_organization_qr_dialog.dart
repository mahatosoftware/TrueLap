import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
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
  LiveCameraService? _cameraService;
  MobileScannerController? _scannerController;
  final _codeCtrl = TextEditingController();
  bool _cameraReady = false;
  bool _handledScan = false;

  bool get _useMobileScanner {
    if (widget.liveCameraService != null) return false;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return false;
    }
    return kIsWeb || Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_useMobileScanner) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [BarcodeFormat.qrCode],
      );
    } else {
      _cameraService = widget.liveCameraService ?? LiveCameraService();
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    final cam = _cameraService;
    if (cam == null) return;
    try {
      await cam.initialize();
      if (mounted && cam.isInitialized) {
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
      _scannerController?.stop();
      final cam = _cameraService;
      if (cam != null && cam.isInitialized) {
        cam.dispose();
        if (mounted) setState(() => _cameraReady = false);
      }
    } else if (state == AppLifecycleState.resumed) {
      _scannerController?.start();
      _initCamera();
    }
  }

  void _onQrDetected(BarcodeCapture capture) {
    if (_handledScan) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;
      final parsed = OrganizationGroupService.parseJoinPayload(raw);
      if (parsed.orgId == null && parsed.code == null) continue;
      _handledScan = true;
      _codeCtrl.text = raw;
      if (mounted) {
        Navigator.of(context).pop(raw);
      }
      return;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _codeCtrl.dispose();
    _scannerController?.dispose();
    if (widget.liveCameraService == null) {
      _cameraService?.dispose();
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
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: TrueLapColors.cyanAccent.withValues(alpha: 0.5)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _scannerController != null
                    ? MobileScanner(
                        controller: _scannerController!,
                        onDetect: _onQrDetected,
                        errorBuilder: (_, error) => Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.qr_code_scanner, size: 36, color: TrueLapColors.cyanAccent),
                                const SizedBox(height: 8),
                                Text(
                                  'Camera unavailable (${error.errorCode.name}). Paste the Organization ID or Join Code below.',
                                  style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : (_cameraReady && _cameraService?.controller != null
                        ? CameraPreview(_cameraService!.controller!)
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
                          )),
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
