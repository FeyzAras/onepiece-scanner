import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'sparsame_kamera.dart';
import 'spiel.dart';
import 'spiel_auswahl.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SparsameKamera.einrichten();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const TcgScannerApp());
}

class TcgScannerApp extends StatelessWidget {
  const TcgScannerApp({super.key});

  static ThemeData thema() => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(primary: kAccent, secondary: kGold, surface: kSurface),
      );

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: thema(),
        home: const SpielAuswahl(),
      );
}
