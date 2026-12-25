import 'package:material_ui/material_ui.dart';

/// Neo-Terminal Telemetry design tokens for dark and light themes.
class AppPalette {
  const AppPalette({
    required this.page,
    required this.card,
    required this.cardElevated,
    required this.border,
    required this.borderBright,
    required this.textPrimary,
    required this.mutedText,
    required this.chipTrack,
    required this.heroStart,
    required this.heroEnd,
    required this.heroBorder,
    required this.accent,
    required this.download,
    required this.upload,
    required this.total,
    required this.positive,
    required this.negative,
    required this.warning,
  });

  final Color page;
  final Color card;
  final Color cardElevated;
  final Color border;
  final Color borderBright;
  final Color textPrimary;
  final Color mutedText;
  final Color chipTrack;

  /// Hero HUD & accent tokens.
  final Color heroStart;
  final Color heroEnd;
  final Color heroBorder;
  final Color accent;

  /// Series & semantic status colours.
  final Color download;
  final Color upload;
  final Color total;
  final Color positive;
  final Color negative;
  final Color warning;

  static const light = AppPalette(
    page: Color(0xFFF2F5F9),
    card: Color(0xFFFFFFFF),
    cardElevated: Color(0xFFF8FAFC),
    border: Color(0xFFD9E2EC),
    borderBright: Color(0xFFB8C7D9),
    textPrimary: Color(0xFF0F172A),
    mutedText: Color(0xFF526071),
    chipTrack: Color(0xFFE8EEF5),
    heroStart: Color(0xFF0B1320),
    heroEnd: Color(0xFF0F2B36),
    heroBorder: Color(0xFF1E4E5F),
    accent: Color(0xFF0284C7),
    download: Color(0xFF0284C7),
    upload: Color(0xFF7C3AED),
    total: Color(0xFF059669),
    positive: Color(0xFF059669),
    negative: Color(0xFFDC2626),
    warning: Color(0xFFD97706),
  );

  static const dark = AppPalette(
    page: Color(0xFF080C12),
    card: Color(0xFF0E141D),
    cardElevated: Color(0xFF141C28),
    border: Color(0xFF1E293B),
    borderBright: Color(0xFF2E3F57),
    textPrimary: Color(0xFFE6EDF6),
    mutedText: Color(0xFF8394AA),
    chipTrack: Color(0xFF151F2E),
    heroStart: Color(0xFF0B1420),
    heroEnd: Color(0xFF0D2832),
    heroBorder: Color(0xFF1B4D5E),
    accent: Color(0xFF22D3EE),
    download: Color(0xFF22D3EE),
    upload: Color(0xFFA78BFA),
    total: Color(0xFF34D399),
    positive: Color(0xFF34D399),
    negative: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
  );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}