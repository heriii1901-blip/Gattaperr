import 'package:material_ui/material_ui.dart';

import '../state/app_store.dart';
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
      const tabs = {
        'anime': 'Anime',
        'manga': 'Manga/Hwa/Hua',
        'video': 'Video',
        'foto': 'Foto',
      };
      return DefaultTabController(
        length: tabs.length,
        initialIndex: tabs.keys.toList().indexOf(store.cat),
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final label in tabs.values) Tab(text: label)],
              onTap: (i) {
                final key = tabs.keys.elementAt(i);
                if (key != 'manga') store.setCat(key);
              },
            ),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final key in tabs.keys)
                    MediaGrid(
                      type: key,
                      list: store.items.where((d) => d.t == key).toList(),
                      onOpen: store.setView,
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
