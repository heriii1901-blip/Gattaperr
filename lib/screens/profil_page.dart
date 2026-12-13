import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Menu Profil: avatar, jumlah per kategori, dan pengaturan.
class ProfilPage extends StatelessWidget {
  final AppStore store;
  const ProfilPage({super.key, required this.store});

  void _soon(BuildContext context) => ScaffoldMessenger.of(context)
      .showSnackBar(
        const SnackBar(
          content: Text('Belum tersedia, diisi di tahap berikutnya'),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final g = GColors.of(context);
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, kNavSpace),
        children: [
          Center(
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: coverGradient('Heri'),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              'Heri',
              style: TextStyle(
                color: g.tx,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Center(
            child: Text(
              'Kolektor anime, video, dan foto',
              style: TextStyle(color: g.mu, fontSize: 14),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in kCats)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: g.ac2,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(k.icon, size: 16, color: g.ac),
                      const SizedBox(width: 6),
                      Text(
                        '${store.items.where((d) => d.t == k.key).length} ${k.label}',
                        style: TextStyle(
                          color: g.ac,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          _Menu('Pengaturan', onTap: () => _soon(context)),
          _Menu(
            'Tema (terang/gelap)',
            onTap: () => store.toggleTheme(
              Theme.of(context).brightness == Brightness.dark,
            ),
          ),
          _Menu('Backup & Restore', onTap: () => _soon(context)),
          _Menu('Tentang', onTap: () => _soon(context)),
        ],
      );
    },
  );
}

class _Menu extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Menu(this.label, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: g.sf,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: g.ln),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: g.tx,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: g.mu),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
