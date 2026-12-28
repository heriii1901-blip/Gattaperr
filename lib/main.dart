import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'services/prefetch.dart';
import 'services/sources/manga/site_prefs.dart';
import 'state/app_store.dart';
import 'state/category_store.dart';
import 'state/reader_prefs.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // bersihkan sisa kunci landscape dari pemutar kalau app sempat ditutup
  SystemChrome.setPreferredOrientations(const []);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SitePrefs.load();
  await CategoryStore.instance.load();
  ReaderPrefs.instance; // muat pengaturan dari awal
  final store = await AppStore.load();
  prefetchCovers([
    for (final x in store.items)
      if (x.cover != null && x.cover!.isNotEmpty) x.cover!,
  ], max: 40);
  runApp(GattaperApp(store: store));
}

class GattaperApp extends StatelessWidget {
  final AppStore store;
  const GattaperApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => MaterialApp(
      title: 'Gattaper',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: store.themeMode,
      home: HomeShell(store: store),
      // Supaya list bisa digeser pakai mouse
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
      ),
      builder: (context, child) {
        if (kReleaseMode || defaultTargetPlatform != TargetPlatform.windows) {
          return child!;
        }
        const layar = Size(360, 780); // ubah kalau mau ukuran HP lain
        const aman = EdgeInsets.only(top: 32, bottom: 20);
        return ColoredBox(
          color: const Color(0xFF202024),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF000000),
                    borderRadius: BorderRadius.circular(44),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(34),
                    child: SizedBox.fromSize(
                      size: layar,
                      child: MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          size: layar,
                          padding: aman,
                          viewPadding: aman,
                        ),
                        child: child!,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
