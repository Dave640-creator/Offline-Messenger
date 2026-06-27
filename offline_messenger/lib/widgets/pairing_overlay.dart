import 'package:flutter/material.dart';
import '../theme.dart';

/// Full-screen-ish overlay shown while a Bluetooth connection is waiting
/// on pairing confirmation -- the security gate that stops the app from
/// silently connecting to any stranger in range. Two distinct modes:
///
/// - **Outgoing** (this device initiated the connection): show the code
///   we generated and ask the user to read it aloud / compare it with
///   what's on the peer's screen, while we wait for their response.
/// - **Incoming** (the peer proposed a code to us): show their code with
///   Accept/Reject buttons.
///
/// Only one of [outgoingCode] / [incomingCode] should be non-null at a
/// time in practice, but both are accepted independently so the caller
/// doesn't need extra branching logic.
class PairingOverlay extends StatelessWidget {
  final String? outgoingCode;
  final String? incomingCode;
  final ValueChanged<bool>? onRespond;

  const PairingOverlay({
    super.key,
    this.outgoingCode,
    this.incomingCode,
    this.onRespond,
  });

  @override
  Widget build(BuildContext context) {
    final isIncoming = incomingCode != null;
    final code = incomingCode ?? outgoingCode ?? '';

    return Container(
      color: Colors.black.withValues(alpha: 0.45),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 32),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: AppColors.signalSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: AppColors.signal,
                  size: 26,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isIncoming ? 'Confirm new connection' : 'Confirm pairing',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isIncoming
                    ? 'Make sure this code matches what\'s shown on the other device before accepting.'
                    : 'Check that this code matches what\'s shown on the other device.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _formatCode(code),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 4,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (isIncoming)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => onRespond?.call(false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          side: const BorderSide(color: AppColors.divider),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Reject',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => onRespond?.call(true),
                        child: const Text('Accept'),
                      ),
                    ),
                  ],
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Splits a 6-digit code into "123 456" for easier visual comparison.
  String _formatCode(String code) {
    if (code.length != 6) return code;
    return '${code.substring(0, 3)} ${code.substring(3)}';
  }
}
