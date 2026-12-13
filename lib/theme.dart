import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Warna Gattaper, sama dengan variabel CSS versi web.
class GColors {
  final Color bg, sf, tx, mu, ac, ac2, ln;
  const GColors({
    required this.bg,
    required this.sf,
    required this.tx,
    required this.mu,
    required this.ac,
    required this.ac2,
    required this.ln,
  });

  static const light = GColors(
    bg: Color(0xFFFBF8FF),
    sf: Color(0xFFF0EBF7),
    tx: Color(0xFF1C1B20),
    mu: Color(0xFF6B6774),
    ac: Color(0xFF6A4FD6),
    ac2: Color(0xFFE3DCFF),
    ln: Color(0xFFDDD6E8),
  );

  static const dark = GColors(
    bg: Color(0xFF121116),
    sf: Color(0xFF1E1C25),
    tx: Color(0xFFE8E4EF),
    mu: Color(0xFF9A95A6),
    ac: Color(0xFFB8A6FF),
    ac2: Color(0xFF3A3260),
    ln: Color(0xFF2D2A38),
  );

  /// Ambil warna sesuai tema aktif: GColors.of(context)
  static GColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

ThemeData buildTheme(Brightness b) {
  final c = b == Brightness.dark ? GColors.dark : GColors.light;
  final base = ThemeData(brightness: b, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: c.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: c.ac, brightness: b)
        .copyWith(surface: c.bg, primary: c.ac),
    textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
        .apply(bodyColor: c.tx, displayColor: c.tx),
  );
}
