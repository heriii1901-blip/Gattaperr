import 'package:material_ui/material_ui.dart';

import '../screens/web_source_page.dart';
import '../services/sources/manga/hub.dart';
import '../services/sources/manga/themesia.dart';
import '../state/repo_store.dart';
import '../theme.dart';
import 'common.dart';

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Kunci scraper bawaan yang cocok dengan ekstensi (null = belum didukung).
String? _builtIn(Ext e) {
  for (final s in mangaSourceChoices()) {
    if (_norm(s.name) == _norm(e.name)) return s.key;
  }
  return null;
}

/// Mode Repo di Cari > Manga: tab Sumber dan Ekstensi.
class RepoBrowser extends StatefulWidget {
  final void Function(String key) onOpenSource;
  const RepoBrowser({super.key, required this.onOpenSource});

  @override
  State<RepoBrowser> createState() => _RepoBrowserState();
}

class _RepoBrowserState extends State<RepoBrowser> {
  final store = RepoStore.instance;
  bool _search = false;
  String _q = '';
  String _lang = 'semua';

  bool _match(Ext e) =>
      e.name.toLowerCase().contains(_q.toLowerCase());

  Future<void> _openExt(Ext e) async {
    var key = _builtIn(e);
    final host = Uri.tryParse(e.site)?.host ?? '';
    if (key == null && host.isNotEmpty) {
      final msg = ScaffoldMessenger.of(context);
      msg.showSnackBar(const SnackBar(content: Text('Membuka sumber…')));
      final ts = Themesia(host);
      try {
        if ((await ts.browse()).isNotEmpty) key = ts.key;
      } catch (_) {}
      msg.hideCurrentSnackBar();
    }
    if (!mounted) return;
    if (key != null) {
      widget.onOpenSource(key);
    } else if (host.isNotEmpty && !e.nsfw) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WebSourcePage(title: e.name, url: e.site),
      ));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${e.name} belum bisa dibaca di app')),
      );
    }
  }

  Widget _tile(Ext e, {required Widget trailing, VoidCallback? onTap}) =>
      ListTile(
        onTap: onTap,
        leading: Image.network(e.icon,
            width: 40,
            height: 40,
            errorBuilder: (_, __, ___) => const Icon(Icons.extension_rounded)),
        title: Text(e.name),
        subtitle: Row(
          children: [
            Text('${e.lang.toUpperCase()} • ${e.version}'),
            if (e.nsfw) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.red.withOpacity(0.6)),
                ),
                child: const Text(
                  '18+',
                  style: TextStyle(
                    color: Colors.red,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        trailing: trailing,
      );

  Widget _sources() {
    final list = store.installed.where(_match).toList();
    if (list.isEmpty) {
      return const Center(child: Text('Pasang dulu dari tab Ekstensi.'));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: kNavSpace),
      children: [
        for (final e in list)
          _tile(
            e,
            onTap: () => _openExt(e),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => store.toggle(e),
            ),
          ),
      ],
    );
  }

  Widget _extensions() {
    if (store.repos.isEmpty) {
      return const Center(
          child: Text('Tambah repo dulu di Pengaturan > Repo.'));
    }
    return FutureBuilder<List<List<Ext>>>(
      future: Future.wait(store.repos.map(store.fetch)),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {}),
              child: const Text('Gagal memuat, coba lagi'),
            ),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final seen = <String>{};
        final list = [
          for (final e in snap.data!.expand((x) => x))
            if ((_lang == 'semua' || _lang == 'all' || e.lang == _lang) &&
                _match(e) &&
                seen.add(e.pkg))
              e,
        ];
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: kNavSpace),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final e = list[i];
            return _tile(
              e,
              trailing: IconButton(
                icon: Icon(store.has(e.pkg)
                    ? Icons.check_rounded
                    : Icons.download_rounded),
                onPressed: () => store.toggle(e),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: ListenableBuilder(
      listenable: store,
      builder: (context, _) => Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: TabBar(tabs: [Tab(text: 'Sumber'), Tab(text: 'Ekstensi')]),
              ),
              IconButton(
                icon: Icon(
                    _search ? Icons.close_rounded : Icons.search_rounded),
                onPressed: () => setState(() {
                  _search = !_search;
                  _q = '';
                }),
              ),
              PopupMenuButton<String>(
                tooltip: 'Bahasa',
                icon: const Icon(Icons.filter_list_rounded),
                onSelected: (v) => setState(() => _lang = v),
                itemBuilder: (_) => [
                  for (final l in const ['id', 'en', 'all', 'semua'])
                    CheckedPopupMenuItem(
                        value: l, checked: l == _lang, child: Text(l)),
                ],
              ),
              PopupMenuButton<bool>(
                onSelected: (_) => store.setMode(false),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: true, child: Text('Mode default')),
                ],
              ),
            ],
          ),
          if (_search)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Cari sumber…'),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
          Expanded(child: TabBarView(children: [_sources(), _extensions()])),
        ],
      ),
    ),
  );
}
