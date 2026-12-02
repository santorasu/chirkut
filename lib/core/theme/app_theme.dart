import 'package:material_ui/material_ui.dart';

/// Material 3 theme.
///
/// Chirkut (চিরকুট) is a little paper note, so the palette is a warm
/// paper/amber seed with soft surfaces — kept simple and tasteful.
class AppTheme {
  AppTheme._();

  static const Color seed = Color(0xFFA9713B); // warm amber-brown, like kraft paper

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFFFBF6EE), // faint paper tint
      appBarTheme: const AppBarTheme(centerTitle: false),
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    );
  }
}
