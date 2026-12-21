import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'anime_detail_page.dart';
import 'manga_detail_page.dart';

/// Menu Terbaru: episode baru dari anime di Koleksi.
/// Diisi tiap kali Koleksi di-refresh (tarik ke bawah di Koleksi, atau tarik di sini).
class TerbaruPage extends StatelessWidget {
  final AppStore store;
  const TerbaruPage({super.key, required this.store});

  void _open(BuildContext context, int aid) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (ctx) => Scaffold(
        body: SafeArea(
          child: AnimeDetailPage(
            aid: aid,
            store: store,
            onBack: () => Navigator.of(ctx).pop(),
          ),
        ),
      ),
    ),
  );

  void _openManga(BuildContext context, String mid) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            body: SafeArea(
              child: MangaDetailPage(
                mid: mid,
                store: store,
                onBack: () => Navigator.of(ctx).pop(),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final g = GColors.of(context);
      final list = store.updates;
      return RefreshIndicator(
        onRefresh: () async {
          await store.refreshLibrary();
        },
        child: list.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(32, 80, 32, kNavSpace),
                children: [
                  Icon(Icons.new_releases_outlined, size: 48, color: g.mu),
                  const SizedBox(height: 12),
                  Text(
                    'Belum ada episode atau chapter baru.\nTarik ke bawah buat cek update anime dan manga di $kNameKoleksi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: g.mu, height: 1.4),
                  ),
                ],
              )
            : ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, kNavSpace),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final u = list[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => u.mid != null
                        ? _openManga(context, u.mid!)
                        : _open(context, u.aid),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 42,
                            height: 58,
                            child: CoverBox(
                              name: u.title,
                              url: u.cover,
                              radius: 6,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  u.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                // anime: "Eps 5", manga: "Bab 5"
                                Text(
                                  u.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: g.mu),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            ago(u.ts),
                            style: TextStyle(fontSize: 11, color: g.mu),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      );
    },
  );
}
