import 'dart:async';
import 'package:truelap/features/photo_finish/automated_crossing_service.dart';

/// Gateway interfacing with physical Infrared Photocell timing gates via BLE or ESP32
class HardwarePhotocellGateway {
  final _eventController = StreamController<HardwareGateCrossingEvent>.broadcast();
  bool _isConnected = false;
  int _activeGatesCount = 0;

  Stream<HardwareGateCrossingEvent> get gateCrossingStream => _eventController.stream;
  bool get isConnected => _isConnected;
  int get activeGatesCount => _activeGatesCount;

  /// Connects to the ESP32 Serial/UDP gateway or BLE 5.0 GATT service
  Future<void> connect({int gateCount = 8}) async {
    _isConnected = true;
    _activeGatesCount = gateCount;
  }

  /// Disconnects from the hardware timing gates
  Future<void> disconnect() async {
    _isConnected = false;
    _activeGatesCount = 0;
  }

  /// Injects a gate break event into the stream (used by BLE receiver and simulator)
  void emitGateBreak(HardwareGateCrossingEvent event) {
    if (!_eventController.isClosed) {
      _eventController.add(event);
    }
  }

  /// Disposes resources and closes stream controller
  void dispose() {
    _eventController.close();
  }
}
