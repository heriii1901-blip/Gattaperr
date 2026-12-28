import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Bar atas halaman detail (anime dan manga): tombol ← menempel di atas dan tidak
/// ikut hilang saat scroll. Judul di bar disembunyikan selama judul di halaman
/// masih kelihatan, lalu muncul pelan (fade) begitu judul di halaman mulai
/// tergeser ke bawah bar. Naik lagi ke atas, judul di bar ikut memudar hilang.
class DetailBar extends StatelessWidget {
  final String title;
  final ScrollController controller; // controller dari CustomScrollView halaman ini
  final VoidCallback onBack;
  final VoidCallback onRefresh;
  final VoidCallback? onCategory;

  /// Jarak scroll (piksel) tempat judul mulai muncul dan sudah penuh.
  /// Kalau muncul terlalu cepat/lambat, geser dua angka ini.
  final double fadeFrom;
  final double fadeTo;
  const DetailBar({
    super.key,
    required this.title,
    required this.controller,
    required this.onBack,
    required this.onRefresh,
    this.onCategory,
    this.fadeFrom = 10,
    this.fadeTo = 50,
  });

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return SliverAppBar(
      pinned: true,
      toolbarHeight: 52,
      backgroundColor: g.bg,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      leading: IconButton(
        tooltip: 'Kembali',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: onBack,
      ),
      titleSpacing: 0,
      title: AnimatedBuilder(
        animation: controller,
        builder: (_, child) {
          final off = controller.hasClients ? controller.offset : 0.0;
          final t = ((off - fadeFrom) / (fadeTo - fadeFrom)).clamp(0.0, 1.0);
          return Opacity(opacity: t, child: child);
        },
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: g.tx,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Menu',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) {
            if (v == 'refresh') onRefresh();
            if (v == 'category') onCategory?.call();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'refresh', child: Text('Muat ulang')),
            if (onCategory != null)
              const PopupMenuItem(
                value: 'category',
                child: Text('Atur kategori'),
              ),
          ],
        ),
      ],
    );
  }
}
