import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Bar atas saat mode seleksi: batal (X), jumlah dipilih, pilih semua, hapus.
class SelectBar extends StatelessWidget {
  final int count;
  final VoidCallback onClose;
  final VoidCallback onAll;
  final VoidCallback onDelete;
  const SelectBar({
    super.key,
    required this.count,
    required this.onClose,
    required this.onAll,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Container(
      height: 48,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      decoration: BoxDecoration(
        color: g.sf2,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Batal',
            icon: const Icon(Icons.close_rounded),
            onPressed: onClose,
          ),
          Expanded(
            child: Text(
              '$count dipilih',
              style: TextStyle(color: g.tx, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Pilih semua',
            icon: const Icon(Icons.select_all_rounded),
            onPressed: onAll,
          ),
          IconButton(
            tooltip: 'Hapus',
            icon: Icon(Icons.delete_outline_rounded, color: g.ac),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

/// Bulatan pilihan di kanan baris (dipakai di Riwayat).
class SelectCircle extends StatelessWidget {
  final bool on;
  const SelectCircle({super.key, required this.on});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? g.ac : Colors.transparent,
        border: Border.all(color: on ? g.ac : g.mu, width: 2),
      ),
      child: on ? Icon(Icons.check_rounded, size: 16, color: g.bg) : null,
    );
  }
}

/// Dialog konfirmasi hapus. Balikannya true kalau dipilih "Hapus".
Future<bool> confirmDelete(BuildContext context, String title) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  return ok == true;
}
