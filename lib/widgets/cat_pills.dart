import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme.dart';

/// Tab kategori ikon saja (gaya tab Library TachiyomiSY): bisa digeser kalau menunya banyak,
/// garis indikator geser mulus di bawah ikon aktif. Tahan lama ikon = muncul namanya.
class CatPills extends StatefulWidget {
  final String cat;
  final ValueChanged<String> onChanged;
  const CatPills({super.key, required this.cat, required this.onChanged});

  @override
  State<CatPills> createState() => _CatPillsState();
}

class _CatPillsState extends State<CatPills> {
  static const _minW = 72.0;
  static const _h = 48.0;
  final _scroll = ScrollController();
  double _tabW = _minW;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CatPills old) {
    super.didUpdateWidget(old);
    if (old.cat != widget.cat) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  // tab aktif digeser ke tengah kalau barisnya lebih lebar dari layar
  void _reveal() {
    if (!_scroll.hasClients) return;
    final i = kCats.indexWhere((e) => e.key == widget.cat);
    final view = _scroll.position.viewportDimension;
    final target = (i * _tabW - (view - _tabW) / 2).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final idx = kCats.indexWhere((e) => e.key == widget.cat);
    return Material(
      color: Colors.transparent,
      child: Container(
        height: _h,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: g.ln)),
        ),
        child: LayoutBuilder(
          builder: (_, box) {
            final w = box.maxWidth / kCats.length;
            _tabW = w < _minW ? _minW : w;
            return SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: _tabW * kCats.length,
                height: _h,
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      left: idx * _tabW + _tabW * .2,
                      bottom: 0,
                      width: _tabW * .6,
                      height: 3,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: g.ac,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final k in kCats)
                          SizedBox(
                            width: _tabW,
                            child: Tooltip(
                              message: k.label,
                              child: InkWell(
                                onTap: () => widget.onChanged(k.key),
                                child: Center(
                                  child: Icon(
                                    k.icon,
                                    size: 26,
                                    color: k.key == widget.cat ? g.ac : g.mu,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
