import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';

class NavItemData {
  final String label;
  final IconData icon;
  const NavItemData(this.label, this.icon);
}

/// Navigasi bawah mengambang (efek kaca) dengan pill yang pindahnya kayak cairan
/// dan tombol + menonjol di tengah. Jumlah menu harus genap; tombol + diselipkan di tengah.
class LiquidNav extends StatefulWidget {
  final List<NavItemData> items;
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onAdd;

  const LiquidNav({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    required this.onAdd,
  });

  @override
  State<LiquidNav> createState() => _LiquidNavState();
}

class _LiquidNavState extends State<LiquidNav> with SingleTickerProviderStateMixin {
  static const _navH = 64.0;
  static const _lift = 26.0; // ruang tambahan di atas nav buat tombol +
  static const _pillW = 62.0;
  static const _pillH = 48.0;

  late final AnimationController _ctl;
  late int _from;
  late int _to;

  // nomor menu -> nomor slot (slot tengah dipakai tombol +)
  int _slotOf(int i) => i < widget.items.length ~/ 2 ? i : i + 1;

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
              child: Icon(it.icon, size: 22, color: color),
            ),
            const SizedBox(height: 3),
            Text(it.label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = GColors.of(context);
    final mid = widget.items.length ~/ 2;
    final slots = widget.items.length + 1;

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
                        top: (_navH - _pillH) / 2,
                        width: r - l,
                        height: _pillH,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: c.ac2,
                            borderRadius: BorderRadius.circular(16),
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
                    for (var i = 0; i < widget.items.length; i++) ...[
                      if (i == mid) const Expanded(child: SizedBox()),
                      Expanded(child: _item(i, c)),
                    ],
                  ]),
                ),
              ),
            ]),
          ),
          // tombol + menonjol ke atas (gaya TikTok)
          Positioned(
            top: _lift - 9,
            left: 0,
            right: 0,
            child: Center(child: _AddButton(onTap: widget.onAdd)),
          ),
        ]);
      }),
    );
  }
}

class _AddButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AddButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = GColors.of(context);
    return _Press(
      onTap: onTap,
      builder: (down) => AnimatedScale(
        scale: down ? .9 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c.ac, Color.lerp(c.ac, const Color(0xFFFF5FA2), .45)!],
            ),
            boxShadow: [BoxShadow(color: c.ac.withValues(alpha: .55), blurRadius: 22, offset: const Offset(0, 8))],
          ),
          child: Icon(Icons.add_rounded, size: 28, color: c.bg),
        ),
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
