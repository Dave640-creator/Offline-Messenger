import 'package:flutter/material.dart';
import '../models/bluetooth_device_info.dart';
import '../theme.dart';

/// A single row in the discovered-devices list: rounded card, device name,
/// a signal-strength hint, and a chevron affordance to connect.
class DeviceCard extends StatelessWidget {
  final BluetoothDeviceInfo device;
  final VoidCallback onTap;

  const DeviceCard({super.key, required this.device, required this.onTap});

  /// Roughly maps RSSI (dBm, typically -100 to -30) to a friendly label.
  String get _proximityLabel {
    if (device.rssi >= -55) return 'Very close';
    if (device.rssi >= -70) return 'Nearby';
    return 'Far';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.signalSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.bluetooth,
                    color: AppColors.signal,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _proximityLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
