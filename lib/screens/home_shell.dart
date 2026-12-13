import 'package:material_ui/material_ui.dart';
import '../theme.dart';
import '../widgets/liquid_nav.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _page = 0;

  static const _items = [
    NavItemData('Koleksi', Icons.collections_bookmark_rounded),
    NavItemData('Riwayat', Icons.history_rounded),
    NavItemData('Cari', Icons.search_rounded),
    NavItemData('Profil', Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    return Scaffold(
      resizeToAvoidBottomInset: false, // keyboard nggak ndorong nav ke atas
      body: SafeArea(
        bottom: false,
        child: Stack(children: [
          // layar diam: judul tetap, cuma isi tengah yang nanti scroll
          Positioned.fill(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _items[_page].label,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              Expanded(
                child: IndexedStack(
                  index: _page,
                  children: [for (final i in _items) _Placeholder(i.label)],
                ),
              ),
            ]),
          ),
          Positioned(
            left: 14,
            right: 14,
            bottom: 14 + bottomInset,
            child: LiquidNav(
              items: _items,
              index: _page,
              onChanged: (i) => setState(() => _page = i),
              onAdd: () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Tombol + diisi di tahap berikutnya')),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  final String name;
  const _Placeholder(this.name);

  @override
  Widget build(BuildContext context) => Center(
        child: Text('Halaman $name', style: TextStyle(color: GColors.of(context).mu)),
      );
}
