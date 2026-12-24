import 'package:material_ui/material_ui.dart';

/// Color palette approved in the Phase 1 design.
abstract final class AppColors {
  static const Color primary = Color(0xFF1565C0);
  static const Color background = Color(0xFFF7F9FC);
  static const Color surface = Colors.white;
  static const Color textDark = Color(0xFF1A1C1E);
  static const Color textMuted = Color(0xFF5F6B7A);
  static const Color infoBackground = Color(0xFFE8F0FB);

  /// Call screen (dark).
  static const Color callBackground = Color(0xFF101822);
  static const Color callSurface = Color(0x22FFFFFF);
  static const Color callOnSurface = Colors.white;
  static const Color callMuted = Color(0xFFB8C1CC);

  /// Status colors.
  static const Color connected = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFB26A00);
  static const Color danger = Color(0xFFD32F2F);

  /// Brighter variants for the dark call screen.
  static const Color connectedOnDark = Color(0xFF66BB6A);
  static const Color warningOnDark = Color(0xFFFFB74D);
  static const Color dangerOnDark = Color(0xFFE57373);
}
