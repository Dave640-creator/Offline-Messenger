import 'package:permission_handler/permission_handler.dart';

/// Centralizes the runtime permission requests Bluetooth (and the
/// background-connection foreground service) needs.
///
/// Android 12+ requires explicit BLUETOOTH_SCAN / BLUETOOTH_CONNECT
/// permissions. Android <12 instead requires (fine) location permission
/// because BLE scan results can reveal location. Android 13+ separately
/// requires POST_NOTIFICATIONS at runtime before any notification --
/// including the foreground service's persistent "Connected to..." one
/// -- can actually be shown to the user. iOS handles Bluetooth through
/// Info.plist usage-description strings, prompted automatically by the
/// OS, but we still request `Permission.bluetooth` so the app behaves
/// consistently across platforms.
class PermissionService {
  /// Requests every permission needed before scanning/connecting.
  /// Returns true only if all required permissions were granted.
  static Future<bool> requestBluetoothPermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.bluetoothAdvertise,
      Permission.locationWhenInUse, // needed for BLE scan on older Android
    ].request();

    return statuses.values.every(
      (status) => status.isGranted || status.isLimited,
    );
  }

  static Future<bool> hasBluetoothPermissions() async {
    final scan = await Permission.bluetoothScan.status;
    final connect = await Permission.bluetoothConnect.status;
    return scan.isGranted && connect.isGranted;
  }

  /// Requests permission to show the foreground service's persistent
  /// notification. No-op (returns true immediately) on platforms/OS
  /// versions where this isn't a runtime permission, since
  /// permission_handler's `request()` already treats "not applicable" as
  /// granted -- explicit here so the call site reads clearly.
  static Future<bool> requestNotificationPermission() async {
    final status = await Permission.notification.request();
    return status.isGranted || status.isLimited;
  }

  /// Opens app settings, useful when a permission was permanently denied.
  static Future<void> openSettings() async {
    await openAppSettings();
  }
}
