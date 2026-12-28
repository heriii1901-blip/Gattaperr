import 'package:material_ui/material_ui.dart';

import '../screens/kategori_page.dart';
import '../state/category_store.dart';

/// Pilih kategori untuk satu judul. null = batal.
Future<Set<String>?> pickCategories(BuildContext context, String item) {
  final store = CategoryStore.instance;
  final sel = {...store.of(item)};
  return showDialog<Set<String>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final custom = store.list
            .where((c) => !CategoryStore.isBuiltIn(c.id))
            .toList();
        return AlertDialog(
          title: const Text('Atur kategori'),
          content: SizedBox(
            width: 320,
            child: custom.isEmpty
                ? const Text('Belum ada kategori buatan sendiri.')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final c in custom)
                        CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          title: Text(c.name),
                          value: sel.contains(c.id),
                          onChanged: (v) => refresh(() {
                            if (v == true) {
                              sel.add(c.id);
                            } else {
                              sel.remove(c.id);
                            }
                          }),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Navigator.push(
                  ctx,
                  MaterialPageRoute(builder: (_) => const KategoriPage()),
                );
                if (ctx.mounted) refresh(() {});
              },
              child: const Text('Kelola'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, sel),
              child: const Text('Simpan'),
            ),
          ],
        );
      },
    ),
  );
}
