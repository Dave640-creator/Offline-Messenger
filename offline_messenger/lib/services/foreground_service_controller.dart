import 'dart:io';
import 'package:flutter/services.dart';

/// Dart-side bridge to the native Android foreground service
/// (`BluetoothForegroundService.kt` + `MainActivity.kt`) that keeps the
/// BLE connection alive while the app is backgrounded.
///
/// Android-only: iOS handles backgrounded Bluetooth differently (via the
/// `bluetooth-central`/`bluetooth-peripheral` background modes declared
/// in Info.plist, see `ios_Info_plist_additions.plist`) and doesn't have
/// an equivalent "foreground service" concept, so every method here is a
/// safe no-op on iOS rather than throwing -- callers don't need to branch
/// on platform themselves.
class ForegroundServiceController {
  static const _channel = MethodChannel('com.offlinemessenger.app/foreground_service');

  /// Starts the persistent "Connected to [peerName]" notification and
  /// promotes the app process to foreground priority, so Android is much
  /// less likely to suspend/kill it while the user isn't looking at the
  /// screen. Call this once a connection reaches
  /// [DeviceConnectionState.connected].
  static Future<void> start(String peerName) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('start', {'peerName': peerName});
    } catch (_) {
      // Foreground service failing to start (e.g. missing notification
      // permission) shouldn't crash the chat -- the connection still
      // works in the foreground, it's just more likely to drop if the
      // user backgrounds the app. Silently ignore here; the permission
      // request flow is what should have surfaced this to the user.
    }
  }

  /// Stops the foreground service and removes its notification. Call
  /// this on disconnect, or when the user leaves the chat screen.
  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {
      // Stopping a service that isn't running is harmless; nothing to
      // surface to the user either way.
    }
  }
}
