import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/main.dart';
import 'package:onepiece_scanner/scanner_view.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_deck_editor.dart';
import 'package:onepiece_scanner/spielprotokoll.dart';
import 'package:onepiece_scanner/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hilfe/schrift.dart';
import 'hilfe/spiel_muster.dart';

/// Die ganze App mit den neuen Spielen auf einem schmalen Handy (360 dp): Auswahl, erste
/// Einrichtung, alle Reiter. Ein Text, der nicht passt, laesst den Test scheitern.
void main() {
  late Directory ordner;

  setUpAll(echteSchriftLaden);

  setUp(() {
    WidgetController.hitTestWarningShouldBeFatal = true;
    ordner = Directory.systemTemp.createTempSync('spiel_app_');
  });
  tearDown(() {
    WidgetController.hitTestWarningShouldBeFatal = false;
    try {
      ordner.deleteSync(recursive: true);
    } catch (_) {
      // Windows haelt manchmal noch eine Datei fest
    }
  });

  Map<String, Object> scan(String id, [int tag = 20]) =>
      {'id': id, 'folder': 'default', 'how': 'number', 'at': DateTime(2026, 12, tag).millisecondsSinceEpoch};

  String sammlung(String? spiel, List<String> ids, {Map<String, int> wunsch = const {}}) => jsonEncode({
        'v': 2,
        'spiel': ?spiel,
        'folders': [{'id': 'default', 'name': 'Meine Sammlung'}],
        'active': 'default',
        'scans': [for (final id in ids) scan(id)],
        if (wunsch.isNotEmpty) 'wishlist': wunsch,
      });

  Future<void> weiter(WidgetTester tester, [int mal = 12]) async {
    for (var i = 0; i < mal; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  /// Dateien lesen braucht echte Zeit - warten, bis [f] da ist.
  Future<void> warteAuf(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 200 && f.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(f, findsWidgets);
    await weiter(tester);
  }

  Future<void> starten(
    WidgetTester tester, {
    Map<String, Object> gespeichert = const {},
    Set<String> geladen = const {},
    double schrift = 1,
  }) async {
    final boten = tester.binding.defaultBinaryMessenger;
    boten.setMockMethodCallHandler(const MethodChannel('google_mlkit_text_recognizer'), (_) async => null);
    boten.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => ordner.path);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = schrift;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues(gespeichert);
    for (final id in geladen) {
      vollesLager(Spiel.finde(id)!, Directory('${ordner.path}/spiele/$id'));
    }
    await tester.pumpWidget(const TcgScannerApp());
    await weiter(tester);
  }

  Future<void> tippe(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await weiter(tester);
  }

  /// Blaettert die oberste Liste, bis [f] zu sehen ist, und tippt darauf.
  Future<void> tippeUnten(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 40 && f.evaluate().isEmpty; i++) {
      await tester.drag(find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical).hitTestable().last, const Offset(0, -250));
      await weiter(tester, 2);
    }
    await tester.ensureVisible(f);
    await weiter(tester, 3);
    await tippe(tester, f);
  }

  Finder reiter(String name) => find.descendant(of: find.byType(NavigationBar), matching: find.text(name));

  Future<void> oeffnen(WidgetTester tester, String id) async {
    final kachel = find.byKey(ValueKey('spiel-$id'));
    await tester.scrollUntilVisible(kachel, 120, scrollable: find.byType(Scrollable).first);
    await weiter(tester, 2);
    await tippe(tester, kachel);
    await warteAuf(tester, find.byType(NavigationBar));
    // Bis auch Preise und Ranglisten gelesen sind
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> abbauen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<CollectionState> stand(WidgetTester tester, Spiel spiel) async =>
      (await tester.runAsync(() => CollectionStore.load(spiel: spiel)))!;

  testWidgets('Auswahl: alle Spiele, Zahl der Karten je Spiel', (tester) async {
    await starten(tester, gespeichert: {
      'collection_v2': sammlung(null, ['OP01-016', 'OP01-025']),
      'collection_v2_mtg': sammlung('mtg', ['CMM-396']),
    });
    for (final s in Spiel.alle) {
      expect(find.byKey(ValueKey('spiel-${s.id}')), findsOneWidget);
      expect(find.text(s.kurz), findsOneWidget);
    }
    expect(find.text('2 Karten'), findsOneWidget);
    expect(find.text('1 Karte'), findsOneWidget);
    await abbauen(tester);
  });

  testWidgets('Auswahl: Jede Kachel zeigt ihr Logo, auch bei grosser Schrift passt alles', (tester) async {
    await starten(tester, schrift: 1.3, gespeichert: {
      for (final s in Spiel.alle) 'collection_v2${s.bereich}': sammlung(s.istOnePiece ? null : s.id, ['X-1']),
    });
    for (final s in Spiel.alle) {
      final kachel = find.byKey(ValueKey('spiel-${s.id}'));
      await tester.scrollUntilVisible(kachel, 120, scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull, reason: s.id);
      final logo = tester.widget<Image>(find.descendant(of: kachel, matching: find.byType(Image)));
      expect((logo.image as AssetImage).assetName, 'assets/logos/${s.id}.png');
      expect(find.descendant(of: kachel, matching: find.byIcon(s.zeichen)), findsNothing, reason: 'das Logo laesst sich laden');
    }
    await abbauen(tester);
  });

  testWidgets('Erste Einrichtung ohne Netz: Meldung und neuer Versuch', (tester) async {
    await starten(tester);
    await tippe(tester, find.byKey(const ValueKey('spiel-lor')));
    await warteAuf(tester, find.text('Erneut versuchen'));
    expect(find.text('Das hat nicht geklappt'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    // Jetzt sind die Daten da
    vollesLager(Spiel.lorcana, Directory('${ordner.path}/spiele/lor'));
    await tippe(tester, find.text('Spiel wechseln'));
    await oeffnen(tester, 'lor');
    expect(find.text('Lorcana'), findsOneWidget);
    await abbauen(tester);
  });

  for (final (id, karten) in [
    ('mtg', ['NEO-266-FOIL', 'CMM-396', 'CMM-396', 'LEA-161']),
    ('pkm', ['BASE1-4', 'SV01-063', 'SV01-063-FOIL']),
    ('lor', ['S1-207', 'S1-42']),
    ('fw', ['FB01-001-ALT', 'FB01-010']),
    ('ff', ['30-001-ALT-FOIL', '1-182', 'RE-137']),
  ]) {
    // Mit der groessten Schrift, die viele einstellen, muss es auch noch passen
    testWidgets('$id: alle fuenf Reiter auf 360 dp, Schrift 130 %', (tester) async {
      final spiel = Spiel.finde(id)!;
      await starten(tester, gespeichert: {'collection_v2_$id': sammlung(id, karten)}, geladen: {id}, schrift: 1.3);
      await oeffnen(tester, id);
      final katalog = musterKatalog(id);
      for (final name in ['Sammlung', 'Karten', 'Übersicht', 'Decks', 'Scannen']) {
        await tippe(tester, reiter(name));
        expect(tester.takeException(), isNull, reason: name);
      }
      await tippe(tester, reiter('Sammlung'));
      final erste = katalog.karte(karten.first)!;
      expect(find.text(erste.name), findsWidgets);
      // Das Blatt der Karte: Preis, Angebote, Verlauf
      await tippe(tester, find.text(erste.name).first);
      expect(find.text(formatEuro(musterPreise[id]![erste.id]!)), findsWidgets);
      await tester.binding.handlePopRoute();
      await weiter(tester);
      await tippe(tester, reiter('Übersicht'));
      await tippeUnten(tester, find.text('Quellen und Hinweise'));
      expect(find.text('Quellen · ${spiel.kurz}'), findsOneWidget);
      await abbauen(tester);
    });
  }

  testWidgets('Scannen: Ausgabe berichtigen, Foil aufnehmen, andere Ausgabe gesucht', (tester) async {
    await starten(tester, gespeichert: {
      'collection_v2_mtg': sammlung('mtg', ['CMM-396'], wunsch: {'LEA-270': 1}),
    }, geladen: {'mtg'});
    await oeffnen(tester, 'mtg');
    await tippe(tester, reiter('Scannen'));
    ScannerView scanner() => tester.widget<ScannerView>(find.byType(ScannerView));

    // Nur der Name gelesen: Die App nimmt die neueste Ausgabe und bietet die andere an
    scanner().onScanned(scanner().matcher!.match('Sol Ring\nArtifact').match!);
    await weiter(tester);
    expect(find.textContaining('Zählt diese Ausgabe?'), findsOneWidget);
    await tippe(tester, find.byTooltip('Andere Ausgabe wählen'));
    await tippe(tester, find.text('Limited Edition Alpha'));
    var s = await stand(tester, Spiel.magic);
    expect(s.scans.map((x) => x.cardId), ['LEA-270', 'CMM-396'], reason: 'das aeltere Exemplar bleibt, wie es war');
    expect(s.wishlist, isEmpty, reason: 'jetzt ist es die gesuchte Ausgabe');
    expect(find.textContaining('Zählt diese Ausgabe?'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await weiter(tester);
    expect(find.textContaining('Von der Wunschliste'), findsOneWidget);

    scanner().onFoil!(true);
    await weiter(tester);
    scanner().onScanned(scanner().matcher!.match('Boseiju, Who Endures\nR 0266\nNEO • EN').match!);
    await weiter(tester);
    s = await stand(tester, Spiel.magic);
    expect(s.scans.first.cardId, 'NEO-266-FOIL');
    await abbauen(tester);
  });

  testWidgets('Zurueck zur Auswahl: kein "Rückgängig" eines geschlossenen Spiels, One Piece unberuehrt', (tester) async {
    final onePiece = sammlung(null, ['OP01-016']);
    await starten(tester, gespeichert: {
      'collection_v2': onePiece,
      'collection_v2_mtg': sammlung('mtg', ['CMM-396', 'LEA-161']),
    }, geladen: {'mtg'});
    await oeffnen(tester, 'mtg');
    await tippe(tester, reiter('Sammlung'));
    await tippe(tester, find.text('Sol Ring').first);
    await tippeUnten(tester, find.text('Entfernen'));
    expect(find.text('Rückgängig'), findsOneWidget);
    await tippe(tester, find.text('Spiel wechseln'));
    expect(find.text('Rückgängig'), findsNothing);
    expect(find.text('1 Karte'), findsNWidgets(2));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('collection_v2'), onePiece);
    expect((await stand(tester, Spiel.magic)).deleted.single.scan.cardId, 'CMM-396');
    await abbauen(tester);
  });

  testWidgets('Rangliste: Commander, Format wechseln, Turnierdeck uebernehmen', (tester) async {
    await starten(tester, gespeichert: {
      'collection_v2_mtg': sammlung('mtg', ['LEA-161', 'LEA-161', 'CMM-404', 'CMM-236']),
    }, geladen: {'mtg'});
    await oeffnen(tester, 'mtg');
    await tippe(tester, reiter('Decks'));
    expect(find.text('Tymna the Weaver'), findsOneWidget);
    expect(find.text('#2'), findsOneWidget);
    expect(find.text('Thrasios, Triton Hero'), findsNothing, reason: 'erst ab 500 Partien');

    await tippe(tester, find.text('Krenko, Mob Boss'));
    expect(find.text('Goblin Party'), findsOneWidget, reason: 'Precon mit diesem Commander');
    await tester.binding.handlePopRoute();
    await weiter(tester);

    await tippe(tester, find.text('Modern'));
    await tippe(tester, find.text('Red Deck Wins'));
    await tippe(tester, find.textContaining('Modern Challenge'));
    expect(find.text('3 von 30 Karten'), findsOneWidget);
    await tippeUnten(tester, find.text('Als eigenes Deck übernehmen'));
    expect(find.byType(SpielDeckEditor), findsOneWidget);
    expect(find.text('Red Deck Wins'), findsWidgets);
    final decks = (await stand(tester, Spiel.magic)).myDecks;
    expect((decks.single.format, decks.single.anzahl), ('modern', 28));
    await abbauen(tester);
  });

  testWidgets('Precon: ansehen und als spielbereites Commander-Deck uebernehmen', (tester) async {
    await starten(tester, geladen: {'mtg'});
    await oeffnen(tester, 'mtg');
    await tippe(tester, reiter('Decks'));
    await tippe(tester, find.text('Precons'));
    expect(find.text('1 Decks'), findsOneWidget, reason: 'vorgewaehlt sind die Commander-Decks');
    await tippe(tester, find.text('Goblin Party'));
    expect(find.text('0 von 100 Karten'), findsOneWidget);
    expect(find.textContaining('Siegquote des Commanders aus'), findsOneWidget);
    await tippeUnten(tester, find.text('Als eigenes Deck übernehmen'));
    expect(find.text('spielbereit'), findsOneWidget);
    expect((await stand(tester, Spiel.magic)).myDecks.single.leaderId, 'CMM-236');

    // Karten hinzufuegen zeigt nur, was zum Commander passt
    await tippeUnten(tester, find.text('Karten hinzufügen'));
    expect(find.byType(SpielDeckSuche), findsOneWidget);
    expect(find.text('Counterspell'), findsNothing);
    await abbauen(tester);
  });

  testWidgets('Eigenes Deck aus einer Textliste, Pokémon', (tester) async {
    await starten(tester, gespeichert: {'collection_v2_pkm': sammlung('pkm', ['SV01-063'])}, geladen: {'pkm'});
    await oeffnen(tester, 'pkm');
    await tippe(tester, reiter('Decks'));
    await tippe(tester, find.text('Meine Decks'));
    await tippe(tester, find.text('Liste einfügen'));
    await tester.enterText(find.byType(TextField).last, 'Pokémon: 4\n4 Pikachu SVI 63\nTrainer: 4\n4 Rare Candy\nEnergy: 52\n52 Lightning Energy');
    await tippe(tester, find.text('Übernehmen'));
    expect(find.byType(SpielDeckEditor), findsOneWidget);
    expect(find.text('spielbereit'), findsOneWidget);
    expect(find.text('1 von 60 Karten in deiner Sammlung'), findsOneWidget);
    await abbauen(tester);
  });

  testWidgets('Spielprotokoll: eintragen, gespeichert, in der Deckliste, geht mit dem Deck', (tester) async {
    await starten(tester, geladen: {'mtg'}, schrift: 1.3);
    await oeffnen(tester, 'mtg');
    await tippe(tester, reiter('Decks'));
    await tippe(tester, find.text('Precons'));
    await tippe(tester, find.text('Goblin Party'));
    await tippeUnten(tester, find.text('Als eigenes Deck übernehmen'));
    await tippeUnten(tester, find.text('Partie eintragen'));
    await tippe(tester, find.text('Gewonnen'));
    // Der meistgespielte Commander der Rangliste steht als Vorschlag da
    await tippe(tester, find.widgetWithText(ActionChip, 'Tymna the Weaver'));
    await tippe(tester, find.text('Weiterer Gegner'));
    await tester.enterText(find.byKey(const ValueKey('gegner-1')), 'thras');
    await weiter(tester);
    await tippe(tester, find.widgetWithText(ActionChip, 'Thrasios, Triton Hero'));
    await tippeUnten(tester, find.text('Speichern'));
    expect(tester.takeException(), isNull);
    final partie = (await stand(tester, Spiel.magic)).myDecks.single.partien.single;
    expect(partie.ergebnis, Ergebnis.sieg);
    expect(partie.gegner, ['Tymna the Weaver', 'Thrasios, Triton Hero']);

    await tester.binding.handlePopRoute();
    await weiter(tester);
    // Eine eigene Zeile - an den Statustext gehaengt, schnitte die Kachel sie bei grosser Schrift ab
    expect(tester.takeException(), isNull);
    await tippe(tester, find.text('1 Partie · 100 % gewonnen'));
    await tippe(tester, find.byType(PopupMenuButton<String>));
    await tippe(tester, find.text('Deck löschen'));
    expect(find.textContaining('Auch das Spielprotokoll mit 1 Partie geht weg.'), findsOneWidget);
    await tippe(tester, find.text('Löschen'));
    expect((await stand(tester, Spiel.magic)).myDecks, isEmpty);
    await abbauen(tester);
  });

  testWidgets('Übersicht: Master-Set neben dem Set, fehlende Foil auf die Wunschliste', (tester) async {
    await starten(tester,
        gespeichert: {'collection_v2_mtg': sammlung('mtg', ['NEO-266', 'NEO-302'])}, geladen: {'mtg'}, schrift: 1.3);
    await oeffnen(tester, 'mtg');
    await tippe(tester, reiter('Übersicht'));
    await tippeUnten(tester, find.text('Master-Set 2 von 4'));
    await tippe(tester, find.text('Master-Set'));
    await tippe(tester, find.text('Foil · 1'));
    expect(tester.takeException(), isNull);
    await tippe(tester, find.text('Fehlende Karte auf die Wunschliste'));
    expect((await stand(tester, Spiel.magic)).wishlist, {'NEO-266-FOIL': 1});
    await abbauen(tester);
  });

  testWidgets('Ohne freie Rangliste stehen die Seiten zum Oeffnen da', (tester) async {
    await starten(tester, geladen: {'fw'});
    await oeffnen(tester, 'fw');
    await tippe(tester, reiter('Decks'));
    for (final l in Spiel.fusionWorld.metaLinks) {
      expect(find.text(l.name), findsOneWidget);
    }
    await abbauen(tester);
  });
}
