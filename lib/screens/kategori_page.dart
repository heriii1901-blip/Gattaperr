import 'package:material_ui/material_ui.dart';

import '../state/category_store.dart';

/// Atur kategori: tombol + di kanan bawah, tahan dan geser untuk pindah posisi.
class KategoriPage extends StatelessWidget {
  const KategoriPage({super.key});

  Future<void> _edit(BuildContext context, [Category? old]) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(old?.name ?? ''),
    );
    if (name == null || name.isEmpty) return;
    final s = CategoryStore.instance;
    if (old == null) {
      s.add(name);
    } else {
      s.rename(old.id, name);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kategori')),
    floatingActionButton: FloatingActionButton(
      onPressed: () => _edit(context),
      child: const Icon(Icons.add_rounded),
    ),
    body: ListenableBuilder(
      listenable: CategoryStore.instance,
      builder: (context, _) {
        final s = CategoryStore.instance;
        return ReorderableListView(
          padding: const EdgeInsets.only(bottom: 90),
          buildDefaultDragHandles: false,
          onReorder: s.move,
          children: [
            for (var i = 0; i < s.list.length; i++)
              ListTile(
                key: ValueKey(s.list[i].id),
                leading: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_handle_rounded),
                ),
                title: Text(s.list[i].name),
                trailing: CategoryStore.isBuiltIn(s.list[i].id)
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_rounded),
                            onPressed: () => _edit(context, s.list[i]),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () => s.remove(s.list[i].id),
                          ),
                        ],
                      ),
              ),
          ],
        );
      },
    ),
  );
}

class _NameDialog extends StatefulWidget {
  final String initial;
  const _NameDialog(this.initial);

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _c.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial.isEmpty ? 'Kategori baru' : 'Ganti nama'),
    content: TextField(
      controller: _c,
      autofocus: true,
      onSubmitted: (_) => _done(),
      decoration: const InputDecoration(hintText: 'Nama kategori'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _done, child: const Text('Simpan')),
    ],
  );
}
