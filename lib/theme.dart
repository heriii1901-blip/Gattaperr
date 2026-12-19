import 'package:material_ui/material_ui.dart';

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
    bg: Color(0xFFE8EAEF),
    sf: Color(0xFFDDE0E7),
    sf2: Color(0xFFD0D4DD),
    tx: Color(0xFF1B1E26),
    mu: Color(0xFF4F5666),
    dis: Color(0xFF8A91A0),
    ac: Color(0xFF2756BF),
    ac2: Color(0xFFC5D3F2),
    ln: Color(0xFFBCC2CE),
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
  final base = ThemeData(brightness: b, useMaterial3: true, fontFamily: 'Inter');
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
    textTheme: _firm(base.textTheme)
        .apply(bodyColor: c.tx, displayColor: c.tx),
  );
}

/// Bobot huruf dinaikkan satu tingkat supaya teks terasa tegas, tidak tipis.
TextTheme _firm(TextTheme t) => t.copyWith(
  bodyLarge: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
  bodyMedium: t.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
  bodySmall: t.bodySmall?.copyWith(fontWeight: FontWeight.w500),
  labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  labelMedium: t.labelMedium?.copyWith(fontWeight: FontWeight.w600),
  labelSmall: t.labelSmall?.copyWith(fontWeight: FontWeight.w600),
  titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
  titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
  titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
  headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
  headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
);
