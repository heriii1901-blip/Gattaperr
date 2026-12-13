import 'package:material_ui/material_ui.dart';

import '../state/app_store.dart';
import '../widgets/cat_pills.dart';
import '../widgets/media_grid.dart';
import 'anime_detail_page.dart';

/// Menu Koleksi: isi favorit/koleksi per kategori. Klik anime -> halaman detail.
class KoleksiPage extends StatelessWidget {
  final AppStore store;
  const KoleksiPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final view = store.viewAid;
      if (view != null) {
        return AnimeDetailPage(
          aid: view,
          store: store,
          onBack: () => store.setView(null),
        );
      }
      final list = store.items.where((d) => d.t == store.cat).toList();
      return Column(
        children: [
          CatPills(cat: store.cat, onChanged: store.setCat),
          Expanded(
            child: MediaGrid(
              type: store.cat,
              list: list,
              onOpen: store.setView,
            ),
          ),
        ],
      );
    },
  );
}
