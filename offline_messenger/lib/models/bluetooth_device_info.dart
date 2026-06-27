import 'package:bluetooth_low_energy/bluetooth_low_energy.dart';

/// Lightweight wrapper around a discovered BLE peripheral.
///
/// Decouples the UI from the bluetooth_low_energy package types so
/// screens never import the BLE package directly.
class BluetoothDeviceInfo {
  final Peripheral peripheral;
  final String name;
  final String id;
  final int rssi;

  BluetoothDeviceInfo({
    required this.peripheral,
    required this.name,
    required this.id,
    required this.rssi,
  });
}

enum DeviceConnectionState {
  searching,
  connecting,
  awaitingPairing,
  connected,
  disconnected,
  failed,
}
