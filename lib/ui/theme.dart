import 'package:flutter/material.dart';

/// BrickNova retro-arcade neon theme. Original palette - deep space navy
/// with neon magenta / cyan / amber accents.
class AppTheme {
  static const bg = Color(0xFF0A0820);
  static const bgPanel = Color(0xFF141232);
  static const neonPink = Color(0xFFFF2D95);
  static const neonCyan = Color(0xFF00E5FF);
  static const neonAmber = Color(0xFFFFC412);
  static const neonViolet = Color(0xFF805AFF);
  static const neonGreen = Color(0xFF00FF8C);
  static const text = Color(0xFFEAF6FF);

  static const pixel = 'PressStart2P';

  static TextStyle pixelText(double size, {Color color = text}) =>
      TextStyle(fontFamily: pixel, fontSize: size, color: color, height: 1.6);

  static ThemeData get theme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(
          primary: neonCyan,
          secondary: neonPink,
          surface: bgPanel,
        ),
        textTheme: TextTheme(
          bodyMedium: pixelText(10),
          bodyLarge: pixelText(12),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: neonCyan),
        ),
      );

  /// Brick palette by HP (1..5) - rotated by level paletteId for variety.
  static const hpPalettes = <List<Color>>[
    [Color(0xFF9D4EDD), Color(0xFFEB5E28), Color(0xFF3A86FF),
     Color(0xFFFFD60A), Color(0xFF00FF8C)], // palette 0
    [Color(0xFFFF2D95), Color(0xFFFFC412), Color(0xFF00E5FF),
     Color(0xFF805AFF), Color(0xFF06D6A0)], // palette 1
    [Color(0xFFEF476F), Color(0xFF118AB2), Color(0xFF06D6A0),
     Color(0xFFFFD166), Color(0xFF8338EC)], // palette 2
    [Color(0xFF00F5D4), Color(0xFF00BBF9), Color(0xFF9B5DE5),
     Color(0xFFF15BB5), Color(0xFFFEE440)], // palette 3
    [Color(0xFFFF6B6B), Color(0xFF4ECDC4), Color(0xFFFFE66D),
     Color(0xFF1A535C), Color(0xFFF7FFF7)], // palette 4
    [Color(0xFFC77DFF), Color(0xFFE0AAFF), Color(0xFF7B2CBF),
     Color(0xFF5A189A), Color(0xFF10002B)], // palette 5
  ];

  static Color brickColor(int paletteId, int hp0) =>
      hpPalettes[paletteId % hpPalettes.length][(hp0 - 1).clamp(0, 4)];
}
