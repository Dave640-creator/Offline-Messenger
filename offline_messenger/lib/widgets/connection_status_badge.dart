import 'package:flutter/material.dart';
import '../models/bluetooth_device_info.dart';
import '../theme.dart';

/// Small dot + label combo showing live connection state in the chat
/// screen's top bar (Connected / Connecting / Searching / Disconnected).
class ConnectionStatusBadge extends StatelessWidget {
  final DeviceConnectionState state;
  final String label;

  const ConnectionStatusBadge({
    super.key,
    required this.state,
    required this.label,
  });

  Color get _dotColor {
    switch (state) {
      case DeviceConnectionState.connected:
        return AppColors.success;
      case DeviceConnectionState.connecting:
      case DeviceConnectionState.searching:
      case DeviceConnectionState.awaitingPairing:
        return AppColors.warning;
      case DeviceConnectionState.failed:
      case DeviceConnectionState.disconnected:
        return AppColors.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: _dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
