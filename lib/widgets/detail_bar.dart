import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Bar atas halaman detail (anime dan manga): tombol ← menempel di atas dan tidak
/// ikut hilang saat scroll, judul di sampingnya, titik tiga di kanan.
class DetailBar extends StatelessWidget {
  final String title;
  final VoidCallback onBack;
  final VoidCallback onRefresh;
  const DetailBar({
    super.key,
    required this.title,
    required this.onBack,
    required this.onRefresh,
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
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: g.tx,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Menu',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) {
            if (v == 'refresh') onRefresh();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'refresh', child: Text('Muat ulang')),
            PopupMenuItem(
              value: 'soon',
              enabled: false,
              child: Text('Fitur lain segera hadir'),
            ),
          ],
        ),
      ],
    );
  }
}
