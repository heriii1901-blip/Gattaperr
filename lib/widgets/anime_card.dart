import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// Kartu anime (cover 2:3): dipakai di Koleksi dan hasil Cari.
class AnimeCard extends StatelessWidget {
  final String title;
  final String? cover;
  final String? badge;
  final VoidCallback? onTap;
  const AnimeCard({
    super.key,
    required this.title,
    this.cover,
    this.badge,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CoverBox(name: title, url: cover),
        if (badge != null && badge!.isNotEmpty)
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
      ],
    ),
  );
}
