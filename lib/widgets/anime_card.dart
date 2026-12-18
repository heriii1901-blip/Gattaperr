import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

/// Kartu anime (cover 2:3): dipakai di Koleksi dan hasil Cari.
/// Mode seleksi (gaya Tachiyomi): kartu mengecil, ada border warna aksen dan ceklis di kanan atas.
class AnimeCard extends StatelessWidget {
  final String title;
  final String? cover;
  final String? badge;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  const AnimeCard({
    super.key,
    required this.title,
    this.cover,
    this.badge,
    this.onTap,
    this.onLongPress,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      onSecondaryTap: onLongPress, // klik kanan di laptop = tahan lama
      child: AnimatedScale(
        scale: selected ? .9 : 1,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CoverBox(name: title, url: cover),
            if (badge != null && badge!.isNotEmpty && !selected)
              Positioned(top: 8, right: 8, child: MiniBadge(badge!)),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(14),
                ),
                child: CaptionOverlay(title),
              ),
            ),
            if (selected)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: g.ac, width: 3),
                    ),
                  ),
                ),
              ),
            if (selected)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: g.ac, shape: BoxShape.circle),
                  child: Icon(Icons.check_rounded, size: 16, color: g.bg),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
