import 'package:material_ui/material_ui.dart';

import '../data/models.dart';

/// Dialog tombol + : tambah judul ke Koleksi (pilih kategori, judul, season untuk anime).
class AddDialog extends StatefulWidget {
  final void Function(String t, String n, int s) onSave;
  const AddDialog({super.key, required this.onSave});

  @override
  State<AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<AddDialog> {
  String _t = 'anime';
  final _n = TextEditingController();
  final _s = TextEditingController(text: '1');

  @override
  void dispose() {
    _n.dispose();
    _s.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _n.text.trim();
    if (name.isEmpty) return;
    final s = int.tryParse(_s.text.trim()) ?? 1;
    widget.onSave(_t, name, s < 1 ? 1 : s);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah ke $kNameKoleksi'),
    content: SizedBox(
      width: 340,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final k in kCats)
                ChoiceChip(
                  avatar: Icon(k.icon, size: 18),
                  label: Text(k.label),
                  selected: _t == k.key,
                  onSelected: (_) => setState(() => _t = k.key),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _n,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(labelText: 'Judul'),
            onSubmitted: (_) => _submit(),
          ),
          if (_t == 'anime') ...[
            const SizedBox(height: 10),
            TextField(
              controller: _s,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Season'),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Simpan')),
    ],
  );
}
