import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Loading dua lapis: progres di belakang, busur berputar di depan.
class ComicLoader extends StatefulWidget {
  final double? value; // 0..1, null = ukuran belum diketahui
  final Color color;
  const ComicLoader({super.key, this.value, required this.color});

  @override
  State<ComicLoader> createState() => _ComicLoaderState();
}

class _ComicLoaderState extends State<ComicLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: (widget.value ?? 0).clamp(0.0, 1.0)),
    duration: const Duration(milliseconds: 250),
    builder: (_, progress, __) => CustomPaint(
      size: const Size.square(48),
      painter: _LoaderPainter(_spin, progress, widget.color),
    ),
  );
}

class _LoaderPainter extends CustomPainter {
  final Animation<double> spin;
  final double progress;
  final Color color;
  _LoaderPainter(this.spin, this.progress, this.color) : super(repaint: spin);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(3);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // belakang: jalur tipis + progres
    p
      ..strokeWidth = 5
      ..color = color.withValues(alpha: .15);
    canvas.drawArc(rect, 0, math.pi * 2, false, p);
    if (progress > 0) {
      p.color = color.withValues(alpha: .5);
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, p);
    }

    // depan: busur yang muter terus
    p
      ..strokeWidth = 3
      ..color = color;
    canvas.drawArc(
        rect, spin.value * math.pi * 2 - math.pi / 2, math.pi / 2.5, false, p);
  }

  @override
  bool shouldRepaint(_LoaderPainter old) =>
      old.progress != progress || old.color != color;
}
