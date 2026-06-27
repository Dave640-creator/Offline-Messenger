import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/bluetooth_device_info.dart';
import '../services/bluetooth_service.dart';
import '../services/permission_service.dart';

/// State management for the Home/Scan screen.
///
/// KEY CHANGE: this provider now also starts ADVERTISING as soon as
/// permissions are granted and Bluetooth is on. This is what was missing
/// before -- without advertising, THIS phone was invisible to other phones
/// scanning for Offline Messenger peers. Now both phones advertise AND
/// scan simultaneously, so either phone can discover the other regardless
/// of which one taps "Scan Devices" first.
class ScanProvider extends ChangeNotifier {
  final BluetoothService _bluetoothService = BluetoothService();

  List<BluetoothDeviceInfo> _devices = [];
  bool _isScanning = false;
  bool _isAdvertising = false;
  bool _bluetoothOn = true;
  String? _errorMessage;

  StreamSubscription<List<BluetoothDeviceInfo>>? _scanSub;

  List<BluetoothDeviceInfo> get devices => List.unmodifiable(_devices);
  bool get isScanning => _isScanning;
  bool get isAdvertising => _isAdvertising;
  bool get bluetoothOn => _bluetoothOn;
  String? get errorMessage => _errorMessage;

  /// Requests permissions, starts advertising (so WE are discoverable),
  /// then starts scanning (so we find OTHERS). Both happen together.
  Future<void> startScan() async {
    _errorMessage = null;

    final granted = await PermissionService.requestBluetoothPermissions();
    if (!granted) {
      _errorMessage =
          'Bluetooth permissions are required to find nearby devices.';
      notifyListeners();
      return;
    }

    _bluetoothOn = await _bluetoothService.isBluetoothOn();
    if (!_bluetoothOn) {
      _errorMessage = 'Please turn on Bluetooth to scan for devices.';
      notifyListeners();
      return;
    }

    _devices = [];
    _isScanning = true;
    notifyListeners();

    // Start advertising FIRST so this phone is discoverable by others
    // who are already scanning. This was the root cause of "nothing
    // appears in the scan list" -- the other phone had nothing to find.
    if (!_bluetoothService.isAdvertising) {
      await _bluetoothService.startAdvertising();
      _isAdvertising = _bluetoothService.isAdvertising;
      notifyListeners();
    }

    // Now also scan for others
    _scanSub?.cancel();
    _scanSub = _bluetoothService.scanResultsStream.listen((results) {
      _devices = results;
      notifyListeners();
    });

    await _bluetoothService.startScan();

    Future.delayed(const Duration(seconds: 15), () {
      if (_isScanning) {
        _isScanning = false;
        notifyListeners();
      }
    });
  }

  Future<void> stopScan() async {
    await _bluetoothService.stopScan();
    _isScanning = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    super.dispose();
  }
}
