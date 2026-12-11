import 'package:flutter/material.dart';

import '../security/session_guard.dart';

class AegisColors {
  static const Color background = Color(0xFF0B0F17);
  static const Color surface = Color(0xFF131B29);
  static const Color surfaceElevated = Color(0xFF1A2538);
  static const Color border = Color(0xFF23324B);
  static const Color cyan = Color(0xFF00E5FF);
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color crimson = Color(0xFFEF4444);
  static const Color violet = Color(0xFF8B5CF6);
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
}

class AegisTheme {
  static ThemeData darkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AegisColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AegisColors.cyan,
        secondary: AegisColors.emerald,
        surface: AegisColors.surface,
        error: AegisColors.crimson,
        onPrimary: Colors.black,
        onSurface: AegisColors.textPrimary,
      ),
      cardTheme: CardThemeData(
        color: AegisColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AegisColors.border),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AegisColors.background,
        foregroundColor: AegisColors.textPrimary,
        elevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AegisColors.surfaceElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AegisColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AegisColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AegisColors.cyan, width: 1.5),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AegisColors.surface,
        indicatorColor: AegisColors.cyan.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  static Color colorForState(SessionState state, double trustScore) {
    switch (state) {
      case SessionState.emergencyMode:
        return AegisColors.crimson;
      case SessionState.trustedGuestMode:
        return AegisColors.violet;
      case SessionState.stepUpLocked:
        return AegisColors.crimson;
      case SessionState.driftWarning:
        return AegisColors.amber;
      case SessionState.ownerActive:
        return trustScore >= 70 ? AegisColors.emerald : AegisColors.amber;
      case SessionState.calibrating:
      case SessionState.unenrolled:
        return AegisColors.cyan;
    }
  }
}
