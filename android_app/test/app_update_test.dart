import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/app_update.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_auswahl.dart';
import 'package:onepiece_scanner/update_service.dart';
import 'package:onepiece_scanner/update_view.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hilfe/schrift.dart';
import 'hilfe/spiel_muster.dart';

/// Nach dem Oeffnen der App weist sie auf ein Update hin: Das Blatt geht von selbst auf - aber nur,
/// wenn es niemanden unterbricht.
void main() {
  late Directory ordner;

  setUpAll(echteSchriftLaden);
  setUp(() {
    WidgetController.hitTestWarningShouldBeFatal = true;
    ordner = Directory.systemTemp.createTempSync('app_update_');
    PackageInfo.setMockInitialValues(
        appName: 'TCG Scanner', packageName: 'x', version: '0.24.0', buildNumber: '1', buildSignature: '');
  });
  tearDown(() {
    WidgetController.hitTestWarningShouldBeFatal = false;
    try {
      ordner.deleteSync(recursive: true);
    } catch (_) {
      // Windows haelt manchmal noch eine Datei fest
    }
  });

  final neu = UpdateInfo(
    version: AppVersion.parse('0.25.0')!,
    released: '2027-02-01',
    minSdk: 24,
    apkUrl: 'https://example.org/x.apk',
    notes: [for (var i = 1; i < 9; i++) 'Neuerung $i, die sich über mehr als eine Zeile erstreckt, damit es eng wird'],
  );

  /// Jede Abfrage beim "Server" wartet, bis der Test sie beantwortet.
  late List<({bool manuell, Duration? abstand, Completer<UpdateCheck> antwort})> fragen;

  Future<void> weiter(WidgetTester tester, [int mal = 12]) async {
    for (var i = 0; i < mal; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  Future<AppUpdate> starten(WidgetTester tester, {String? einziges}) async {
    fragen = [];
    final update = AppUpdate(frage: ({required manuell, abstand}) {
      final antwort = Completer<UpdateCheck>();
      fragen.add((manuell: manuell, abstand: abstand, antwort: antwort));
      return antwort.future;
    });
    final boten = tester.binding.defaultBinaryMessenger;
    boten.setMockMethodCallHandler(const MethodChannel('google_mlkit_text_recognizer'), (_) async => null);
    boten.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => ordner.path);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({
      if (einziges != null)
        'spiele_ordnung_v1': jsonEncode({
          'reihenfolge': <String>[],
          'aus': [for (final s in Spiel.alle) if (s.id != einziges) s.id],
        }),
    });
    if (einziges != null) vollesLager(Spiel.finde(einziges)!, Directory('${ordner.path}/spiele/$einziges'));
    await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(useMaterial3: true), home: SpielAuswahl(update: update)));
    await weiter(tester, 4);
    addTearDown(update.dispose);
    return update;
  }

  Future<void> abbauen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> tippe(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await weiter(tester);
  }

  final blatt = find.text('Jetzt aktualisieren'), streifen = find.byType(UpdateBanner);

  testWidgets('Update da: das Blatt geht auf, nach „Später" ist bis zum naechsten Oeffnen Ruhe', (tester) async {
    final update = await starten(tester);
    expect(fragen.single.manuell, isFalse);
    expect(fragen.single.abstand, isNull, reason: 'beim Oeffnen wird immer gefragt');
    fragen.single.antwort.complete(UpdateCheck(angebot: neu));
    await weiter(tester);
    expect(blatt, findsOneWidget);
    expect(find.text('Version 0.25.0'), findsOneWidget);
    await tippe(tester, find.text('Später'));
    expect(blatt, findsNothing);
    expect(streifen, findsNothing);

    // Eine weitere Meldung oeffnet es nicht noch einmal
    update.hinweisAusblenden();
    await weiter(tester);
    expect(blatt, findsNothing);
    await abbauen(tester);
  });

  testWidgets('kein Update, kein Netz oder zu frueh gefragt: nichts zu sehen', (tester) async {
    for (final antwort in [
      const UpdateCheck(),
      const UpdateCheck(fehler: 'kein Netz'),
      const UpdateCheck(gedrosselt: true),
    ]) {
      await starten(tester);
      fragen.single.antwort.complete(antwort);
      await weiter(tester);
      expect(blatt, findsNothing);
      expect(streifen, findsNothing);
      await abbauen(tester);
    }
  });

  testWidgets('kommt die Antwort erst nach zehn Sekunden, bleibt es beim Streifen', (tester) async {
    await starten(tester);
    await tester.pump(const Duration(seconds: 11));
    fragen.single.antwort.complete(UpdateCheck(angebot: neu));
    await weiter(tester);
    expect(blatt, findsNothing);
    expect(streifen, findsOneWidget);
    await tippe(tester, streifen);
    expect(blatt, findsOneWidget);
    await abbauen(tester);
  });

  testWidgets('ist schon etwas anderes offen, legt es sich nicht darueber', (tester) async {
    await starten(tester);
    await tippe(tester, find.text('Anpassen'));
    fragen.single.antwort.complete(UpdateCheck(angebot: neu));
    await weiter(tester);
    expect(blatt, findsNothing);
    await tester.binding.handlePopRoute();
    await weiter(tester);
    expect(streifen, findsOneWidget);
    await abbauen(tester);
  });

  testWidgets('zurueck aus dem Hintergrund: hoechstens einmal am Tag, und nur der Streifen', (tester) async {
    final update = await starten(tester);
    fragen.single.antwort.complete(const UpdateCheck());
    await weiter(tester);
    await tester.pump(const Duration(seconds: 11));
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await weiter(tester);
    expect(fragen, hasLength(2));
    expect(fragen.last.abstand, const Duration(hours: 24));
    fragen.last.antwort.complete(UpdateCheck(angebot: neu));
    await weiter(tester);
    expect(blatt, findsNothing);
    expect(streifen, findsOneWidget);

    // Eine spaetere Abfrage ohne Ergebnis nimmt den Hinweis nicht wieder weg
    unawaited(update.nachsehen());
    fragen.last.antwort.complete(const UpdateCheck(gedrosselt: true));
    await weiter(tester);
    expect(streifen, findsOneWidget);
    await abbauen(tester);
  });

  Future<void> imSpiel(WidgetTester tester) async {
    for (var i = 0; i < 200 && find.byType(NavigationBar).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 5));
    }
    expect(find.byType(NavigationBar), findsOneWidget);
    await weiter(tester, 6);
  }

  testWidgets('das einzige Spiel ist schon offen: dort geht es auf, und nur einmal', (tester) async {
    await starten(tester, einziges: 'mtg');
    await imSpiel(tester);
    fragen.single.antwort.complete(UpdateCheck(angebot: neu));
    await weiter(tester);
    expect(blatt, findsOneWidget);
    await tippe(tester, find.text('Später'));
    expect(blatt, findsNothing);
    expect(streifen, findsNothing);
    await abbauen(tester);
  });

  testWidgets('beim Scannen stoert es nicht', (tester) async {
    await starten(tester, einziges: 'mtg');
    await imSpiel(tester);
    await tippe(tester, find.descendant(of: find.byType(NavigationBar), matching: find.text('Scannen')));
    fragen.single.antwort.complete(UpdateCheck(angebot: neu));
    await weiter(tester);
    expect(blatt, findsNothing);
    await abbauen(tester);
  });
}
