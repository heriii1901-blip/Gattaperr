import 'package:device_preview/device_preview.dart';
import 'package:device_preview/presets.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'services/prefetch.dart';
import 'services/sources/manga/site_prefs.dart';
import 'state/app_store.dart';
import 'theme.dart';

Future<void> main() async {
  // Bingkai HP hanya saat tes di Windows. Harus sebelum ensureInitialized.
  if (!kReleaseMode && defaultTargetPlatform == TargetPlatform.windows) {
    DevicePreview.enable();
    await DevicePreview.controller.applyPreset(DevicePresets.galaxyS25);
  }
  WidgetsFlutterBinding.ensureInitialized();
  await SitePrefs.load();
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
    ),
  );
}
