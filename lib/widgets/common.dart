import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models.dart';
import '../services/sources/manga/hub.dart' show coverHeaders;

/// Ruang kosong di bawah isi halaman supaya nggak ketutup navigasi mengambang.
const double kNavSpace = 140;

/// Buka link di browser.
Future<void> openUrl(String url) async {
  final u = Uri.tryParse(url);
  if (url.isEmpty || u == null) return;
  try {
    await launchUrl(u, mode: LaunchMode.externalApplication);
  } catch (_) {
    // gagal buka, abaikan
  }
}

/// Kotak cover: gradien dari nama, ditimpa gambar kalau ada.
class CoverBox extends StatelessWidget {
  final String name;
  final String? url;
  final double radius;
  const CoverBox({super.key, required this.name, this.url, this.radius = 14});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: coverGradient(name))),
        if (url != null && url!.isNotEmpty)
          Image.network(
            url!,
            headers: coverHeaders(url!),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
      ],
    ),
  );
}

/// Label kecil di pojok kartu.
class MiniBadge extends StatelessWidget {
  final String text;
  const MiniBadge(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .6),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Teks judul di bawah kartu, di atas gradasi gelap.
class CaptionOverlay extends StatelessWidget {
  final String text;
  const CaptionOverlay(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black.withValues(alpha: .75)],
      ),
    ),
    child: Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Grid ala Pinterest: tinggi tiap tile beda-beda, kolom menyesuaikan lebar layar.
class Masonry extends StatelessWidget {
  final List<Widget> children;
  final double gap;
  const Masonry({super.key, required this.children, this.gap = 10});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final n = math.max(2, (box.maxWidth / 170).floor());
      final cols = List.generate(n, (_) => <Widget>[]);
      for (var i = 0; i < children.length; i++) {
        cols[i % n].add(
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: children[i],
          ),
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < n; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(child: Column(children: cols[i])),
          ],
        ],
      );
    },
  );
}
