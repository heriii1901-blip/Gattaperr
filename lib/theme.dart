import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Warna Gattaper, sama dengan variabel CSS versi web.
class GColors {
  final Color bg, sf, sf2, tx, mu, dis, ac, ac2, ln;
  const GColors({
    required this.bg,
    required this.sf,
    required this.sf2,
    required this.tx,
    required this.mu,
    required this.dis,
    required this.ac,
    required this.ac2,
    required this.ln,
  });

  static const light = GColors(
    bg: Color(0xFFF6F8FC),
    sf: Color(0xFFEDF0F6),
    sf2: Color(0xFFE3E7EF),
    tx: Color(0xFF1A1D23),
    mu: Color(0xFF5B6270),
    dis: Color(0xFF9AA1AE),
    ac: Color(0xFF1A73E8),
    ac2: Color(0xFFD6E4FB),
    ln: Color(0xFFD5DAE3),
  );

  static const dark = GColors(
    bg: Color(0xFF16181D),
    sf: Color(0xFF1E2128),
    sf2: Color(0xFF262A33),
    tx: Color(0xFFE6E8EC),
    mu: Color(0xFFA0A6B2),
    dis: Color(0xFF6B7280),
    ac: Color(0xFF8AB4F8),
    ac2: Color(0xFF2A3A57),
    ln: Color(0xFF2F343E),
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
    colorScheme: ColorScheme.fromSeed(seedColor: c.ac, brightness: b).copyWith(
      surface: c.bg,
      primary: c.ac,
      onPrimary: b == Brightness.dark ? c.bg : Colors.white,
      surfaceContainer: c.sf2, // menu titik tiga, dropdown
      surfaceContainerHigh: c.sf2, // dialog
      outline: c.ln,
      outlineVariant: c.ln,
    ),
    dividerColor: c.ln,
    textTheme: GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
        .apply(bodyColor: c.tx, displayColor: c.tx),
  );
}
