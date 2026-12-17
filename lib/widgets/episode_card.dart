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
    final sub = ep.title.isNotEmpty ? ep.title : ep.aired;
    void toggle() => WatchStore.instance.toggleDone(aid, ep.no);

    return Opacity(
      opacity: done ? 0.45 : 1,
      child: Material(
        color: g.sf,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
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
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Episode ${ep.no}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: g.ac,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (ep.filler)
                            Text(
                              'Filler',
                              style: TextStyle(color: g.mu, fontSize: 10),
                            ),
                          if (done)
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: g.ac,
                              ),
                            ),
                        ],
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: g.tx, fontSize: 12),
                        ),
                    ],
                  ),
                ),
              ),
              if (w != null && w.progress > 0)
                LinearProgressIndicator(
                  value: w.progress,
                  minHeight: 4,
                  color: g.ac,
                  backgroundColor: g.ac2,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
