import 'package:material_ui/material_ui.dart';
import 'screens/home_shell.dart';
import 'theme.dart';

void main() => runApp(const GattaperApp());

class GattaperApp extends StatelessWidget {
  const GattaperApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Gattaper',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: const HomeShell(),
      );
}
