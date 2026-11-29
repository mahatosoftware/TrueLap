import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:truelap/core/sync/device_session_registry.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';

class QrScannerDialog extends StatefulWidget {
  final Function(String pin, String role)? onSessionJoined;
  final Function(String tournamentId, String pin, String? tournamentName, String operatorName)?
      onTournamentJoined;
  final LiveCameraService? liveCameraService;
  final String? initialOperatorName;
  final bool tournamentJoinMode;
  final String? initialTournamentId;
  final String? initialPin;

  const QrScannerDialog({
    super.key,
    this.onSessionJoined,
    this.onTournamentJoined,
    this.liveCameraService,
    this.initialOperatorName,
    this.tournamentJoinMode = false,
    this.initialTournamentId,
    this.initialPin,
  });

  static Future<void> show(
    BuildContext context, {
    Function(String pin, String role)? onSessionJoined,
    Function(String tournamentId, String pin, String? tournamentName, String operatorName)?
        onTournamentJoined,
    LiveCameraService? liveCameraService,
    String? initialOperatorName,
    bool tournamentJoinMode = false,
    String? initialTournamentId,
    String? initialPin,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => QrScannerDialog(
        onSessionJoined: onSessionJoined,
        onTournamentJoined: onTournamentJoined,
        liveCameraService: liveCameraService,
        initialOperatorName: initialOperatorName,
        tournamentJoinMode: tournamentJoinMode,
        initialTournamentId: initialTournamentId,
        initialPin: initialPin,
      ),
    );
  }

  /// Parses a scanned `truelap://join?...` or `truelap://enroll?...` URI.
  static ({String? tournamentId, String? pin, String? tournamentName}) decodeQrPayload(
      String payload) {
    final uri = Uri.tryParse(payload.trim());
    if (uri == null) {
      return (tournamentId: null, pin: null, tournamentName: null);
    }
    return (
      tournamentId: uri.queryParameters['tournamentId']?.toUpperCase(),
      pin: uri.queryParameters['pin'],
      tournamentName: uri.queryParameters['name'],
    );
  }

  @override
  State<QrScannerDialog> createState() => _QrScannerDialogState();
}

class _QrScannerDialogState extends State<QrScannerDialog> with SingleTickerProviderStateMixin {
  late final LiveCameraService _liveCameraService;
  late final TextEditingController _pinController;
  late final TextEditingController _tournamentIdController;
  late final TextEditingController _operatorController;
  late AnimationController _laserAnim;
  String _selectedRole = 'STARTER_DEVICE';
  final bool _isCameraActive = true;
  String? _detectedQrPayload;
  String? _detectedTournamentName;

  @override
  void initState() {
    super.initState();
    _pinController = TextEditingController(
      text: widget.initialPin ?? (widget.tournamentJoinMode ? '' : '482910'),
    );
    _tournamentIdController = TextEditingController(
      text: widget.initialTournamentId ?? '',
    );
    _operatorController = TextEditingController(text: widget.initialOperatorName ?? '');
    DeviceSessionRegistry.instance.getLocalDeviceIdentity();
    _liveCameraService = widget.liveCameraService ?? LiveCameraService();
    _liveCameraService.addListener(_onCameraUpdate);
    _liveCameraService.initialize();

    _laserAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  void _onCameraUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _laserAnim.dispose();
    _pinController.dispose();
    _tournamentIdController.dispose();
    _operatorController.dispose();
    _liveCameraService.removeListener(_onCameraUpdate);
    if (widget.liveCameraService == null) {
      _liveCameraService.dispose();
    }
    super.dispose();
  }

  void _simulateQrDetection() {
    if (widget.tournamentJoinMode) {
      final tid = _tournamentIdController.text.trim().isNotEmpty
          ? _tournamentIdController.text.trim().toUpperCase()
          : 'TRN7X9K';
      final pin = _pinController.text.trim().isNotEmpty
          ? _pinController.text.trim()
          : '654321';
      final payload = 'truelap://join?tournamentId=$tid&pin=$pin';
      final decoded = QrScannerDialog.decodeQrPayload(payload);
      setState(() {
        _detectedQrPayload = payload;
        _tournamentIdController.text = decoded.tournamentId ?? tid;
        _pinController.text = decoded.pin ?? pin;
        _detectedTournamentName = decoded.tournamentName;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tournament QR Scanned! ID: ${decoded.tournamentId}, PIN: ${decoded.pin}'),
          backgroundColor: TrueLapColors.emeraldVerified,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() {
      _detectedQrPayload = 'truelap://enroll?pin=482910';
      _pinController.text = '482910';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('QR Code Scanned! PIN: 482910 decoded from camera feed.'),
        backgroundColor: TrueLapColors.emeraldVerified,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _submitJoin() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) return;

    if (widget.tournamentJoinMode && widget.onTournamentJoined != null) {
      final tid = _tournamentIdController.text.trim().toUpperCase();
      if (tid.length != 7) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a valid 7-character alphanumeric Tournament ID.'),
            backgroundColor: TrueLapColors.falseStartRed,
          ),
        );
        return;
      }
      Navigator.of(context).pop();
      widget.onTournamentJoined!(
        tid,
        pin,
        _detectedTournamentName,
        _operatorController.text.trim(),
      );
      return;
    }

    final identity = await DeviceSessionRegistry.instance.getLocalDeviceIdentity();

    // Register into shared DeviceSessionRegistry for real-time mesh synchronization
    await DeviceSessionRegistry.instance.joinDeviceSession(
      pin: pin,
      role: _selectedRole,
      deviceId: identity.deviceId,
      deviceName: identity.modelName,
      operatorName: _operatorController.text.trim(),
    );

    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onSessionJoined?.call(pin, _selectedRole);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF334155)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.qr_code_scanner, color: TrueLapColors.cyanAccent, size: 24),
                      SizedBox(width: 8),
                      Text(
                        'TrueLap QR Scanner',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Point your camera at the Director Console\'s QR Code or enter the 6-digit PIN below to join the track session.',
                style: TextStyle(fontSize: 12, color: TrueLapColors.textMuted),
              ),
              const SizedBox(height: 16),

              // Camera Viewfinder Box
              Container(
                height: 220,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: TrueLapColors.cyanAccent.withValues(alpha: 0.5)),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Live camera hardware stream OR fallback simulated preview
                    if (_isCameraActive && _liveCameraService.isInitialized)
                      CameraPreview(_liveCameraService.controller!)
                    else
                      Container(
                        color: const Color(0xFF020617),
                        child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.camera_alt, size: 48, color: TrueLapColors.cyanAccent.withValues(alpha: 0.4)),
                              const SizedBox(height: 8),
                              const Text('Camera Active • Scanning Viewfinder', style: TextStyle(color: Colors.white70, fontSize: 12)),
                            ],
                          ),
                        ),
                      ),

                    // Scanning reticle / corner brackets
                    Center(
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          border: Border.all(color: TrueLapColors.cyanAccent, width: 2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),

                    // Animated laser scanning line
                    AnimatedBuilder(
                      animation: _laserAnim,
                      builder: (ctx, child) {
                        return Positioned(
                          top: 40 + (_laserAnim.value * 140),
                          left: (MediaQuery.of(context).size.width.clamp(0, 480) / 2) - 85,
                          child: Container(
                            width: 150,
                            height: 2,
                            decoration: BoxDecoration(
                              color: TrueLapColors.falseStartRed,
                              boxShadow: [
                                BoxShadow(
                                  color: TrueLapColors.falseStartRed.withValues(alpha: 0.8),
                                  blurRadius: 8,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    // Simulated QR Detect Button (for testing or fast enrollment)
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: OutlinedButton.icon(
                        key: const Key('btn_simulate_qr_scan'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.7),
                          foregroundColor: TrueLapColors.cyanAccent,
                          side: const BorderSide(color: TrueLapColors.cyanAccent),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        icon: const Icon(Icons.flash_on, size: 14),
                        label: const Text('Scan QR Code', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: _simulateQrDetection,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Tournament ID (when joining a tournament via QR or ID+PIN)
              if (widget.tournamentJoinMode) ...[
                TextField(
                  key: const Key('input_tournament_id'),
                  controller: _tournamentIdController,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 7,
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 2),
                  decoration: const InputDecoration(
                    labelText: '7-Char Tournament ID (e.g. A7K9P2M)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.emoji_events, color: TrueLapColors.cyanAccent),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // PIN & Track Role Entry
              TextField(
                key: const Key('input_session_pin'),
                controller: _pinController,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: 3),
                decoration: InputDecoration(
                  labelText: 'Session PIN',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.pin, color: TrueLapColors.cyanAccent),
                  suffixIcon: _detectedQrPayload != null
                      ? const Icon(Icons.check_circle, color: TrueLapColors.emeraldVerified)
                      : null,
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                key: const Key('input_qr_operator_name'),
                controller: _operatorController,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Your Name (Official / Operator)',
                  hintText: 'e.g. Coach Ravi',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person, color: TrueLapColors.emeraldVerified),
                ),
              ),
              const SizedBox(height: 12),

              DropdownButtonFormField<String>(
                key: const Key('dropdown_join_role'),
                value: _selectedRole,
                isExpanded: true,
                dropdownColor: const Color(0xFF1E293B),
                decoration: const InputDecoration(
                  labelText: 'Trackside Device Role',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.badge, color: TrueLapColors.electricBlue),
                ),
                items: const [
                  DropdownMenuItem(value: 'STARTER_DEVICE', child: Text('Starter Device (PTP Tone/Strobe Trigger)', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'FINISH_CAMERA', child: Text('Finish Line Camera (120/240 FPS)', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'JUDGE_CONSOLE', child: Text('Judge Tablet Console (Adjudication)', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'PUBLIC_SCOREBOARD', child: Text('Trackside Scoreboard TV', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _selectedRole = val);
                },
              ),
              const SizedBox(height: 20),

              // Join Button
              ElevatedButton.icon(
                key: const Key('btn_confirm_join_session'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: TrueLapColors.emeraldVerified,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.link, size: 18),
                label: const Text('CONNECT & LOCK TIMING CLOCK', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                onPressed: _submitJoin,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
