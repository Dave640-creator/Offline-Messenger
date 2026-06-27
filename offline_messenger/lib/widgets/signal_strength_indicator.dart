import 'package:flutter/material.dart';
import '../theme.dart';

/// Three-bar signal-strength indicator showing live BLE RSSI.
///
/// RSSI ranges (approximate, varies by device/environment):
///   >= -55 dBm : excellent  → 3 bars (all green)
///   >= -70 dBm : good       → 2 bars (green)
///   >= -85 dBm : fair       → 1 bar  (amber)
///    < -85 dBm : poor       → 1 bar  (red)  ← connection may drop soon
class SignalStrengthIndicator extends StatelessWidget {
  final int? rssi; // null = not yet measured / not connected

  const SignalStrengthIndicator({super.key, this.rssi});

  int get _bars {
    if (rssi == null) return 0;
    if (rssi! >= -55) return 3;
    if (rssi! >= -70) return 2;
    return 1;
  }

  Color get _color {
    if (rssi == null) return AppColors.textSecondary;
    if (rssi! >= -70) return AppColors.success;
    if (rssi! >= -85) return AppColors.warning;
    return AppColors.danger;
  }

  @override
  Widget build(BuildContext context) {
    final bars = _bars;
    final color = _color;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(3, (i) {
        final active = i < bars;
        final height = 6.0 + (i * 3.0); // 6, 9, 12 px
        return Padding(
          padding: const EdgeInsets.only(left: 2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 4,
            height: height,
            decoration: BoxDecoration(
              color: active
                  ? color
                  : AppColors.textSecondary.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }
}
