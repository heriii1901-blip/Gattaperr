import 'package:material_ui/material_ui.dart';

import '../data/media_models.dart';
import '../state/watch_store.dart';
import '../theme.dart';

class EpisodeCard extends StatelessWidget {
  final int aid;
  final EpisodeItem ep;
  final VoidCallback onTap;
  const EpisodeCard({
    super.key,
    required this.aid,
    required this.ep,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final w = WatchStore.instance.get(aid, ep.no);
    final done = w?.done ?? false;
    // redup begitu sudah ditonton sedikit pun
    final started = done || (w?.seen ?? false) || (w != null && w.progress > 0);
    final shown = done ? 1.0 : (w?.progress ?? 0.0);
    final sub = [
      if (ep.filler) 'Filler',
      ep.title.isNotEmpty ? ep.title : ep.aired,
    ].where((e) => e.isNotEmpty).join(' • ');
    void toggle() => WatchStore.instance.toggleDone(aid, ep.no);

    return Material(
      color: g.sf,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: g.ln),
      ),
      child: InkWell(
        onTap: onTap,
        onLongPress: toggle,
        onSecondaryTap: toggle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Opacity(
                opacity: 1, // redup lewat warna teks, bukan transparansi
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Eps ${ep.no}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: started ? g.dis : g.tx,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: started ? g.dis : g.mu,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (started && shown > 0)
              LinearProgressIndicator(
                value: shown,
                minHeight: 5,
                color: g.ac,
                backgroundColor: g.ac2,
              ),
          ],
        ),
      ),
    );
  }
}
