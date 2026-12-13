import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme.dart';

/// Tab kategori (Anime / Video / Foto) bentuk pill lonjong, indikatornya geser mulus.
class CatPills extends StatelessWidget {
  final String cat;
  final ValueChanged<String> onChanged;
  const CatPills({super.key, required this.cat, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final idx = kCats.indexWhere((e) => e.key == cat);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: g.sf,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: g.ln),
        ),
        child: LayoutBuilder(
          builder: (_, box) {
            final w = box.maxWidth / kCats.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutBack,
                  left: idx * w,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: g.ac2,
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final k in kCats)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(k.key),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  k.icon,
                                  size: 18,
                                  color: k.key == cat ? g.ac : g.mu,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  k.label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: k.key == cat ? g.ac : g.mu,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
