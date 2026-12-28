import 'package:material_ui/material_ui.dart';

import '../screens/kategori_page.dart';
import '../state/category_store.dart';

/// Pilih kategori untuk satu judul. null = batal.
/// fresh = judul belum difavoritkan, jadi yang tercentang cuma default.
Future<Set<String>?> pickCategories(
  BuildContext context,
  String item, {
  bool fresh = false,
}) {
  final store = CategoryStore.instance;
  final sel = {...(fresh ? store.defaultOf(item) : store.of(item))};
  return showDialog<Set<String>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        return AlertDialog(
          title: const Text('Atur kategori'),
          content: SizedBox(
            width: 320,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final c in store.list)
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
