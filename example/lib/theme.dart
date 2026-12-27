import 'package:material_ui/material_ui.dart';

abstract final class BankColors {
  static const green = Color(0xFF14532D);
  static const greenSoft = Color(0xFFDDEBDF);
  static const paper = Color(0xFFF6F5F0);
  static const ink = Color(0xFF17211B);
  static const muted = Color(0xFF5B665F);
  static const line = Color(0xFFE1E2DA);
  static const error = Color(0xFFB3261E);
}

final bankTheme = ThemeData(
  fontFamily: 'Inter',
  scaffoldBackgroundColor: BankColors.paper,
  colorScheme: ColorScheme.fromSeed(
    seedColor: BankColors.green,
    primary: BankColors.green,
    surface: BankColors.paper,
    onSurface: BankColors.ink,
    error: BankColors.error,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: BankColors.paper,
    foregroundColor: BankColors.ink,
    elevation: 0,
    scrolledUnderElevation: 0,
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: BankColors.line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: BankColors.line),
    ),
  ),
);
