import 'package:material_ui/material_ui.dart';

import '../state/repo_store.dart';

const _contoh =
    'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json';

class RepoPage extends StatelessWidget {
  const RepoPage({super.key});

  Future<void> _add(BuildContext context) async {
    final ctl = TextEditingController(text: _contoh);
    final url = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Tambah repo'),
        content: TextField(controller: ctl, maxLines: 3, minLines: 1),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          TextButton(
              onPressed: () => Navigator.pop(d, ctl.text.trim()),
              child: const Text('Tambah')),
        ],
      ),
    );
    if (url == null || url.isEmpty || !context.mounted) return;
    final msg = ScaffoldMessenger.of(context);
    msg.showSnackBar(const SnackBar(content: Text('Memeriksa repo…')));
    try {
      await RepoStore.instance.addRepo(url);
      msg.hideCurrentSnackBar();
    } catch (_) {
      msg.showSnackBar(
          const SnackBar(content: Text('Repo tidak bisa dibaca')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Repo')),
    floatingActionButton: FloatingActionButton(
      onPressed: () => _add(context),
      child: const Icon(Icons.add_rounded),
    ),
    body: ListenableBuilder(
      listenable: RepoStore.instance,
      builder: (context, _) {
        final s = RepoStore.instance;
        if (s.repos.isEmpty) {
          return const Center(child: Text('Belum ada repo.'));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
          children: [
            for (final url in s.repos)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.extension_rounded),
                  title: Text(Uri.tryParse(url)?.pathSegments.firstOrNull ??
                      'Repo'),
                  subtitle: Text(url,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => s.removeRepo(url),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
