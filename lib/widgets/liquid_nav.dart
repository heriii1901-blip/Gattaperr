import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';

class NavItemData {
  final String label;
  final IconData icon;
  final int badge; // angka notif di ikon (0 = nggak tampil)
  const NavItemData(this.label, this.icon, {this.badge = 0});
}

/// Navigasi bawah mengambang (efek kaca) dengan pill yang pindahnya kayak cairan
/// Semua menu sama besar, nggak ada tombol tambahan.
class LiquidNav extends StatefulWidget {
  final List<NavItemData> items;
  final int index;
  final ValueChanged<int> onChanged;
  
  const LiquidNav({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  @override
  State<LiquidNav> createState() => _LiquidNavState();
}

class _LiquidNavState extends State<LiquidNav> with SingleTickerProviderStateMixin {
  static const _navH = 80.0;
  static const _lift = 0.0;
  static const _pillW = 64.0;
  static const _pillH = 32.0; // pill cuma ngelilingi ikon, label di bawahnya
  static const _iconSize = 28.0;
  static const _labelH = 16.0;
  // jarak dari atas nav ke pill, supaya pill pas di belakang ikon
  static const _pillTop =
      (_navH - (_iconSize + 3 + _labelH)) / 2 + _iconSize / 2 - _pillH / 2;

  late final AnimationController _ctl;
  late int _from;
  late int _to;

  // nomor menu = nomor slot
  int _slotOf(int i) => i;
  
  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 540), value: 1);
    _from = _to = _slotOf(widget.index);
  }

  @override
  void didUpdateWidget(LiquidNav old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _from = _to;
      _to = _slotOf(widget.index);
      _ctl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Widget _item(int i, GColors c) {
    final on = i == widget.index;
    final it = widget.items[i];
    final color = on ? c.ac : c.mu;
    return _Press(
      onTap: () => widget.onChanged(i),
      builder: (down) => SizedBox(
        height: _navH,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // ditekan: mendem cepat, dilepas: mantul kayak per
            AnimatedScale(
              scale: down ? .8 : 1,
              duration: Duration(milliseconds: down ? 100 : 450),
              curve: down ? Curves.easeOut : Curves.elasticOut,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(it.icon, size: 28, color: color),
                  if (it.badge > 0)
                    Positioned(right: -9, top: -6, child: _Badge(it.badge)),
                ],
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: _labelH,
              child: Text(it.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = GColors.of(context);
    final slots = widget.items.length;

    return SizedBox(
      height: _navH + _lift,
      child: LayoutBuilder(builder: (context, box) {
        final slotW = (box.maxWidth - 20) / slots;
        double leftOf(int slot) => 10 + slot * slotW + (slotW - _pillW) / 2;

        return Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: _navH,
            child: Stack(children: [
              // bayangan
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 30, offset: const Offset(0, 10)),
                    ],
                  ),
                ),
              ),
              // kaca
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.sf.withValues(alpha: .7),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: c.ln),
                      ),
                    ),
                  ),
                ),
              ),
              // pill cair: sisi depan melaju duluan, sisi belakang menyusul sambil mantul
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _ctl,
                  builder: (_, __) {
                    final t = _ctl.value;
                    final fl = leftOf(_from);
                    final tl = leftOf(_to);
                    final goRight = tl > fl;
                    final lead = const Interval(0, .3, curve: Curves.easeIn).transform(t);
                    final trail = const Interval(.28, 1, curve: Cubic(.34, 1.4, .64, 1)).transform(t);
                    final l = lerpDouble(fl, tl, goRight ? trail : lead)!;
                    final r = lerpDouble(fl + _pillW, tl + _pillW, goRight ? lead : trail)!;
                    return Stack(children: [
                      Positioned(
                        left: l,
                        top: _pillTop,
                        width: r - l,
                        height: _pillH,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                             color: c.ac2,
                            borderRadius: BorderRadius.circular(_pillH / 2),
                            boxShadow: [BoxShadow(color: c.ac.withValues(alpha: .4), blurRadius: 18)],
                          ),
                        ),
                      ),
                    ]);
                  },
                ),
              ),
              // menu
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(children: [
                    for (var i = 0; i < widget.items.length; i++)
                      Expanded(child: _item(i, c)),
                  ]),
                ),
              ),
            ]),
          ),
        ]);
      }),
    );
  }
}

/// Bulatan angka notif di pojok ikon menu (gaya WhatsApp).
class _Badge extends StatelessWidget {
  final int n;
  const _Badge(this.n);

  @override
  Widget build(BuildContext context) {
    final c = GColors.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.ac,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.sf, width: 1.5),
      ),
      child: Text(
        n > 9 ? '9+' : '$n',
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c.bg),
      ),
    );
  }
}

/// Pembungkus tap yang ngasih tahu builder lagi ditekan atau nggak.
class _Press extends StatefulWidget {
  final VoidCallback onTap;
  final Widget Function(bool down) builder;
  const _Press({required this.onTap, required this.builder});

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: widget.builder(_down),
      );
}
