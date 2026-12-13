import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Menu Riwayat: yang terbaru di atas. Tahan lama = mode pilih, lalu hapus dari riwayat
/// (item di Koleksi tetap ada).
class RiwayatPage extends StatefulWidget {
  final AppStore store;
  const RiwayatPage({super.key, required this.store});

  @override
  State<RiwayatPage> createState() => _RiwayatPageState();
}

class _RiwayatPageState extends State<RiwayatPage> {
  bool _selecting = false;
  final Set<int> _picked = {};

  void _toggle(int id) => setState(() {
    if (!_picked.add(id)) _picked.remove(id);
  });

  void _longPress(int id) {
    HapticFeedback.mediumImpact();
    setState(() {
      _selecting = true;
      _picked.add(id);
    });
  }

  void _exit() => setState(() {
    _selecting = false;
    _picked.clear();
  });

  Future<void> _delete() async {
    if (_picked.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${_picked.length} dari riwayat?'),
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
    if (ok != true) return;
    widget.store.removeHist(_picked.toList());
    _exit();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final g = GColors.of(context);
      // paling baru di atas, yang sudah dihapus dari riwayat disembunyiin
      final list = widget.store.items.where((d) => !d.hid).toList()
        ..sort((a, b) => b.ts.compareTo(a.ts));

      if (list.isEmpty) {
        return Center(
          child: Text('Riwayat kosong.', style: TextStyle(color: g.mu)),
        );
      }

      return Stack(
        children: [
          Column(
            children: [
              if (_selecting)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                  child: Row(
                    children: [
                      Text(
                        '${_picked.length} dipilih',
                        style: TextStyle(
                          color: g.tx,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      TextButton(onPressed: _exit, child: const Text('Batal')),
                    ],
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, kNavSpace),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _Row(
                    item: list[i],
                    selecting: _selecting,
                    on: _picked.contains(list[i].id),
                    onTap: () {
                      if (_selecting) _toggle(list[i].id);
                    },
                    onLongPress: () => _longPress(list[i].id),
                  ),
                ),
              ),
            ],
          ),
          if (_selecting)
            Positioned(
              right: 20,
              bottom: 118,
              child: FloatingActionButton(
                heroTag: null,
                onPressed: _picked.isEmpty ? null : _delete,
                child: const Icon(Icons.delete_rounded),
              ),
            ),
        ],
      );
    },
  );
}

class _Row extends StatelessWidget {
  final CollectionItem item;
  final bool selecting;
  final bool on;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _Row({
    required this.item,
    required this.selecting,
    required this.on,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final cat = catOf(item.t);
    return Material(
      color: on ? g.ac2.withValues(alpha: .55) : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              if (selecting) ...[
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? g.ac : Colors.transparent,
                    border: Border.all(color: on ? g.ac : g.mu, width: 2),
                  ),
                  child: on
                      ? Icon(Icons.check_rounded, size: 14, color: g.bg)
                      : null,
                ),
                const SizedBox(width: 10),
              ],
              SizedBox(
                width: 56,
                height: 56,
                child: CoverBox(name: item.n, url: item.cover, radius: 12),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.n,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: g.tx,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(cat.icon, size: 14, color: g.ac),
                        const SizedBox(width: 4),
                        Text(
                          cat.label,
                          style: TextStyle(
                            color: g.ac,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ago(item.ts),
                      style: TextStyle(color: g.mu, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
