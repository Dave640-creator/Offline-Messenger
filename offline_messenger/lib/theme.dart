import 'package:flutter/material.dart';

/// Centralized design tokens for "Offline Messenger".
///
/// Design direction: the brief asks for clean, minimal, Messenger/Claude-
/// style chat UI -- so the signature move here is restraint rather than
/// novelty. The one deliberate accent is a deep indigo ("signal" color),
/// chosen to evoke a Bluetooth/radio-wave feeling without resorting to the
/// literal Bluetooth blue (#0082FC), which would look like a system icon
/// rather than a considered brand color. Sent bubbles use the signal color;
/// received bubbles use a quiet neutral, so the eye instantly separates
/// "mine" from "theirs" without needing to read alignment first.
class AppColors {
  static const Color signal = Color(0xFF4338CA); // deep indigo - sent bubbles, primary actions
  static const Color signalSoft = Color(0xFFEEF2FF); // tint for subtle highlights
  static const Color surface = Color(0xFFFFFFFF);
  static const Color background = Color(0xFFF7F7F9);
  static const Color bubbleReceived = Color(0xFFF0F0F3);
  static const Color textPrimary = Color(0xFF1A1A1F);
  static const Color textSecondary = Color(0xFF6B6B76);
  static const Color success = Color(0xFF22C55E); // connected
  static const Color warning = Color(0xFFF59E0B); // searching/connecting
  static const Color danger = Color(0xFFEF4444); // failed/disconnected
  static const Color divider = Color(0xFFE7E7EC);
}

class AppTheme {
  static ThemeData get light {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: base.colorScheme.copyWith(
        primary: AppColors.signal,
        surface: AppColors.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.textPrimary,
        displayColor: AppColors.textPrimary,
        fontFamily: 'Roboto',
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.signal,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      dividerColor: AppColors.divider,
    );
  }
}
