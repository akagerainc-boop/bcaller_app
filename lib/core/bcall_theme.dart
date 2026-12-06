import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colour tokens taken from the BCall Figma file (light + dark).
@immutable
class BCallPalette {
  const BCallPalette({
    required this.bg,
    required this.card,
    required this.border,
    required this.text,
    required this.muted,
    required this.inverse,
    required this.onInverse,
    required this.inverseMuted,
    required this.track,
    required this.success,
    required this.danger,
    required this.dangerBg,
    required this.dangerBorder,
  });

  final Color bg;
  final Color card;
  final Color border;
  final Color text;
  final Color muted;

  /// Highlight surface (black in light mode, white in dark mode).
  final Color inverse;
  final Color onInverse;
  final Color inverseMuted;

  /// Inactive bars, disabled buttons.
  final Color track;
  final Color success;
  final Color danger;
  final Color dangerBg;
  final Color dangerBorder;

  static const light = BCallPalette(
    bg: Color(0xFFFFFFFF),
    card: Color(0xFFF5F5F5),
    border: Color(0xFFE8E8E8),
    text: Color(0xFF000000),
    muted: Color(0xFF6B6B6B),
    inverse: Color(0xFF000000),
    onInverse: Color(0xFFFFFFFF),
    inverseMuted: Color(0xFFB0B0B0),
    track: Color(0xFFD9D9D9),
    success: Color(0xFF1B8A3A),
    danger: Color(0xFFD92D20),
    dangerBg: Color(0xFFFEF0EF),
    dangerBorder: Color(0xFFF7D4D1),
  );

  static const dark = BCallPalette(
    bg: Color(0xFF000000),
    card: Color(0xFF121212),
    border: Color(0xFF262626),
    text: Color(0xFFFFFFFF),
    muted: Color(0xFF8C8C8C),
    inverse: Color(0xFFFFFFFF),
    onInverse: Color(0xFF000000),
    inverseMuted: Color(0xFF6B6B6B),
    track: Color(0xFF3A3A3A),
    success: Color(0xFF3DDC84),
    danger: Color(0xFFFF4D3F),
    dangerBg: Color(0xFF1C0F0E),
    dangerBorder: Color(0xFF3A1D1A),
  );
}

extension BCallContext on BuildContext {
  BCallPalette get bc => Theme.of(this).brightness == Brightness.dark
      ? BCallPalette.dark
      : BCallPalette.light;

  /// Montserrat text style using the current palette.
  TextStyle bcText(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
    double? spacing,
  }) {
    return GoogleFonts.montserrat(
      fontSize: size,
      fontWeight: weight,
      color: color ?? bc.text,
      height: height,
      letterSpacing: spacing,
    );
  }
}

class BCallTheme {
  BCallTheme._();

  static ThemeData light() => _build(Brightness.light, BCallPalette.light);
  static ThemeData dark() => _build(Brightness.dark, BCallPalette.dark);

  static ThemeData _build(Brightness brightness, BCallPalette p) {
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.inverse,
        brightness: brightness,
      ).copyWith(surface: p.bg),
      textTheme: GoogleFonts.montserratTextTheme(base.textTheme),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );
  }
}
