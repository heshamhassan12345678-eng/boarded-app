import 'package:material_ui/material_ui.dart';

/// Colours from the concept: a white board with dark floating controls.
abstract final class BoardedColors {
  static const board = Color(0xFFFFFFFF);
  static const panel = Color(0xFF1E1F22);
  static const panelRaised = Color(0xFF2B2D31);
  // The icon colour of the Material Symbols in the original Assets folder.
  static const onPanel = Color(0xFFE3E3E3);
  static const onPanelMuted = Color(0xFF6E7178);
  static const accent = Color(0xFF4C8DFF);
  static const handle = Color(0xFF6E6E73);
}

ThemeData boardedTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: BoardedColors.accent);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: BoardedColors.board,
    drawerTheme: const DrawerThemeData(
      backgroundColor: BoardedColors.panel,
      scrimColor: Color(0x8A000000),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
