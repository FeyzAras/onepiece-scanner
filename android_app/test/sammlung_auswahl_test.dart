import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/anzahl_regler.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/collection_view.dart';

import 'hilfe/schrift.dart';

/// Mehrere Karten auf einmal entfernen und Exemplare mit Plus und Minus - in Handygroesse.
void main() {
  OpCard karte(String id, String name) =>
      OpCard(id: id, baseId: id, alt: false, name: name, rarity: 'R', cardType: 'CHARACTER', effect: '');
  final zoro = karte('OP01-025', 'Zoro');
  final nami = karte('OP01-016', 'Nami');
  final luffy = karte('OP01-003', 'Luffy');

  CollectionEntry e(OpCard k, int tag, {String ordner = 'default', Angaben angaben = Angaben.leer}) =>
      CollectionEntry(card: k, folderId: ordner, how: 'number', at: DateTime(2026, 12, tag), angaben: angaben);

  late List<CollectionEntry> bestand;
  late List<List<CollectionEntry>> entfernt;
  late List<ScanFolder> ordner;
  late List<(int, String)> verschoben;
  String? neuerOrdner;
  late int scannerGeoeffnet;
  late int geloeschteGeoeffnet;
  late int tauschlisteGeoeffnet;

  Future<void> aufbauen(WidgetTester tester, List<CollectionEntry> eintraege,
      {int geloescht = 0, double schrift = 1, bool laedt = false}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    bestand = eintraege;
    entfernt = [];
    ordner = const [ScanFolder(id: 'default', name: 'Meine Sammlung'), ScanFolder(id: 'tausch', name: 'Tausch')];
    verschoben = [];
    neuerOrdner = 'Binder';
    scannerGeoeffnet = 0;
    geloeschteGeoeffnet = 0;
    tauschlisteGeoeffnet = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(schrift)),
        child: child!,
      ),
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => CollectionView(
            entries: bestand,
            folders: ordner,
            laedt: laedt,
            onScannen: () => scannerGeoeffnet++,
            onVerschieben: (l, ziel) => setState(() {
              verschoben.add((l.length, ziel.name));
              for (var i = 0; i < bestand.length; i++) {
                if (l.any((x) => identical(x, bestand[i]))) bestand[i] = bestand[i].mit(folderId: ziel.id);
              }
            }),
            onNeuerOrdner: () async {
              final name = neuerOrdner;
              if (name == null) return null;
              final neu = ScanFolder(id: name.toLowerCase(), name: name);
              setState(() => ordner = [...ordner, neu]);
              return neu;
            },
            onEntfernen: (l) => setState(() {
              entfernt.add(l);
              bestand.removeWhere((x) => l.any((y) => identical(x, y)));
            }),
            onEinsDazu: (k, ordner) => setState(
                () => bestand.insert(0, CollectionEntry(card: k, folderId: ordner, how: 'manual', at: DateTime(2026, 12, 26)))),
            onAngaben: (neu) => setState(() {
              for (var i = 0; i < bestand.length; i++) {
                final a = neu[bestand[i]];
                if (a != null) bestand[i] = bestand[i].mit(angaben: a);
              }
            }),
            onTauschliste: () => tauschlisteGeoeffnet++,
            onGeloeschte: () => geloeschteGeoeffnet++,
            geloeschteAnzahl: geloescht,
            onSwitchArtwork: (_, _, {bool wahlZuruecksetzen = false}) {},
            variantsOf: (k) => [k],
            onManageFolders: () {},
            onImport: () {},
            priceOf: (_) => 1,
            versionenVon: (_) => const [],
            wahlVon: (_) => null,
            onWaehleVersion: (_, _) {},
            priceAsOf: '',
          ),
        ),
      ),
    ));
  }

  /// Die Ordnerleiste scrollt seitlich - mit der breiten Testschrift liegt "Tausch" ausserhalb.
  Future<void> ordnerWaehlen(WidgetTester tester, String name) async {
    final chip = find.widgetWithText(FilterChip, name);
    final leiste = find.ancestor(of: find.byType(FilterChip).first, matching: find.byType(ListView)).first;
    await tester.dragUntilVisible(chip, leiste, Offset(name == 'Alle Ordner' ? 60 : -60, 0));
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }

  testWidgets('lange druecken startet die Auswahl, mehrere gehen zusammen', (tester) async {
    await aufbauen(tester, [e(zoro, 5), e(nami, 4), e(nami, 3), e(luffy, 2)]);
    await tester.longPress(find.text('Zoro'));
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsOneWidget);
    await tester.tap(find.text('Nami'));
    await tester.pumpAndSettle();
    expect(find.text('2 ausgewählt'), findsOneWidget);

    await tester.tap(find.text('3 Karten entfernen'));
    await tester.pumpAndSettle();
    expect(find.text('Aus der Sammlung entfernen'), findsOneWidget);
    await tester.tap(find.text('3 Karten entfernen').last);
    await tester.pumpAndSettle();
    expect(entfernt.single.map((x) => x.card.name), ['Zoro', 'Nami', 'Nami']);
    expect(bestand.map((x) => x.card.name), ['Luffy']);
    expect(find.textContaining('ausgewählt'), findsNothing, reason: 'die Auswahl ist beendet');
  });

  testWidgets('je Karte laesst sich die Anzahl senken', (tester) async {
    final neu = e(nami, 9), mitte = e(nami, 5), alt = e(nami, 1);
    await aufbauen(tester, [neu, mitte, alt]);
    await tester.tap(find.text('Auswählen'));
    await tester.pumpAndSettle();
    expect(find.text('Karten antippen'), findsOneWidget);
    await tester.tap(find.text('Nami'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 Karten entfernen'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eine weniger'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 Karten entfernen'));
    await tester.pumpAndSettle();
    expect(entfernt.single, [neu, mitte], reason: 'zuerst die neuesten');
    expect(bestand, [alt]);
  });

  testWidgets('die Auswahl uebersteht die Suche', (tester) async {
    await aufbauen(tester, [e(zoro, 5), e(nami, 4), e(luffy, 2)]);
    await tester.longPress(find.text('Zoro'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nami');
    await tester.pumpAndSettle();
    expect(find.text('Zoro'), findsNothing);
    await tester.tap(find.text('Alle'));
    await tester.pumpAndSettle();
    expect(find.text('2 ausgewählt'), findsOneWidget);
    await tester.tap(find.text('Keine'));
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsOneWidget, reason: 'nur die sichtbaren werden abgewaehlt');
  });

  testWidgets('im Ordner ausgewaehlt gehen nur dessen Exemplare; ein Wechsel leert die Auswahl', (tester) async {
    final hier = e(nami, 4), dort = e(nami, 3, ordner: 'tausch');
    await aufbauen(tester, [hier, dort]);
    await ordnerWaehlen(tester, 'Tausch');
    await tester.longPress(find.text('Nami'));
    await tester.pumpAndSettle();
    expect(find.text('1 Karte entfernen'), findsOneWidget);
    await ordnerWaehlen(tester, 'Alle Ordner');
    expect(find.text('Karten antippen'), findsOneWidget);
    await ordnerWaehlen(tester, 'Tausch');
    await tester.tap(find.text('Nami'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Karte entfernen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Karte entfernen').last);
    await tester.pumpAndSettle();
    expect(entfernt.single, [dort]);
  });

  testWidgets('Abbrechen entfernt nichts, Schliessen und Zurueck beenden die Auswahl', (tester) async {
    await aufbauen(tester, [e(zoro, 5)]);
    await tester.longPress(find.text('Zoro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 Karte entfernen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(entfernt, isEmpty);
    expect(find.text('1 ausgewählt'), findsOneWidget);
    await tester.tap(find.byTooltip('Auswahl beenden'));
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsNothing);

    await tester.longPress(find.text('Zoro'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsNothing);
    expect(find.text('Zoro'), findsOneWidget, reason: 'die App bleibt offen');
  });

  testWidgets('Plus und Minus im Kartenblatt zaehlen mit, ohne es zu schliessen', (tester) async {
    await aufbauen(tester, [e(nami, 4)]);
    await tester.tap(find.text('Nami'));
    await tester.pumpAndSettle();
    expect(find.text('×1'), findsOneWidget);
    expect(find.text('Plus legt in „Meine Sammlung" ab'), findsOneWidget);
    await tester.tap(find.byTooltip('Noch eine gleiche Karte'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Noch eine gleiche Karte'));
    await tester.pumpAndSettle();
    expect(bestand, hasLength(3));
    expect(bestand.first.folderId, 'default');
    expect(find.descendant(of: find.byType(AnzahlRegler), matching: find.text('×3')), findsOneWidget);
    expect(find.text('Alle 3 entfernen'), findsOneWidget);
    expect(find.text('zusammen 3,00 €'), findsOneWidget);

    await tester.tap(find.byTooltip('Eine entfernen'));
    await tester.pumpAndSettle();
    expect(bestand, hasLength(2));
    expect(entfernt.single.single.how, 'manual', reason: 'das zuletzt hinzugefuegte geht zuerst');
    expect(find.text('In deiner Sammlung'), findsOneWidget);
  });

  testWidgets('das letzte Exemplar zu entfernen schliesst das Blatt', (tester) async {
    await aufbauen(tester, [e(nami, 4), e(zoro, 3)]);
    await tester.tap(find.text('Nami'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.delete_outline), findsNWidgets(2), reason: 'Papierkorb am Regler und am Knopf unten');
    await tester.tap(find.byTooltip('Entfernen'));
    await tester.pumpAndSettle();
    expect(find.text('In deiner Sammlung'), findsNothing);
    expect(bestand.single.card.name, 'Zoro');
  });

  testWidgets('ein langes Kartenblatt endet unter der Statusleiste', (tester) async {
    await aufbauen(tester, [e(zoro, 5), e(nami, 4)]);
    // Niedriger Bildschirm: Das Blatt braucht mehr Platz, als da ist
    tester.view.physicalSize = const Size(1080, 1290);
    tester.view.padding = const FakeViewPadding(top: 120);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zoro'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(BottomSheet)).dy, 40, reason: '120 Pixel bei dreifacher Dichte');
    expect(tester.takeException(), isNull);
  });

  testWidgets('im Ordner-Filter legt Plus in diesen Ordner', (tester) async {
    await aufbauen(tester, [e(nami, 4), e(nami, 3, ordner: 'tausch')]);
    await ordnerWaehlen(tester, 'Tausch');
    await tester.tap(find.text('Nami'));
    await tester.pumpAndSettle();
    expect(find.text('×1'), findsOneWidget, reason: 'gezaehlt wird im gezeigten Ordner');
    await tester.tap(find.byTooltip('Noch eine gleiche Karte'));
    await tester.pumpAndSettle();
    expect(bestand.first.folderId, 'tausch');
  });

  group('Verschieben', () {
    setUpAll(echteSchriftLaden);
    Future<void> tippe(WidgetTester tester, Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    List<(String, String)> wo() => [for (final x in bestand) (x.card.name, x.folderId)];

    testWidgets('mehrere einzelne Karten: Ordner antippen genuegt', (tester) async {
      await aufbauen(tester, [e(zoro, 5), e(nami, 4), e(luffy, 2)]);
      await tester.longPress(find.text('Zoro'));
      await tester.pumpAndSettle();
      await tippe(tester, find.text('Nami'));
      await tippe(tester, find.text('Verschieben'));
      expect(find.text('Wohin verschieben?'), findsOneWidget);
      expect(find.text('Hier liegen sie schon'), findsOneWidget, reason: 'der eigene Ordner ist kein Ziel');
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      expect(wo(), [('Zoro', 'tausch'), ('Nami', 'tausch'), ('Luffy', 'default')]);
      expect(verschoben, [(2, 'Tausch')]);
      expect(find.textContaining('ausgewählt'), findsNothing, reason: 'die Auswahl ist beendet');
      expect(entfernt, isEmpty);
    });

    testWidgets('mehrfach vorhanden: Anzahl waehlen, getrennt nach Sprache und Zustand', (tester) async {
      const japanisch = Angaben(sprache: Sprache.ja, zustand: Zustand.nm);
      await aufbauen(tester, [e(nami, 9), e(nami, 5, angaben: japanisch), e(nami, 4), e(zoro, 3)]);
      await tester.longPress(find.text('Nami'));
      await tester.pumpAndSettle();
      await tippe(tester, find.text('Zoro'));
      await tippe(tester, find.text('Verschieben'));
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      expect(find.text('Nach „Tausch"'), findsOneWidget);
      expect(find.text('Japanisch · NM'), findsOneWidget);
      // Nur die japanische und Zoro sollen mit
      await tippe(tester, find.byTooltip('Eine weniger').first);
      await tippe(tester, find.byTooltip('Eine weniger').first);
      await tippe(tester, find.text('2 Karten verschieben'));
      expect([for (final x in bestand) (x.angaben.kurz, x.folderId)],
          [('', 'default'), ('Japanisch · NM', 'tausch'), ('', 'default'), ('', 'tausch')]);
    });

    testWidgets('aus "Alle Ordner": was schon am Ziel liegt, zaehlt nicht mit', (tester) async {
      await aufbauen(tester, [e(nami, 9), e(nami, 5, ordner: 'tausch')]);
      await tester.longPress(find.text('Nami'));
      await tester.pumpAndSettle();
      await tippe(tester, find.text('Verschieben'));
      expect(find.textContaining('schon'), findsNothing, reason: 'beide Ordner sind moegliche Ziele');
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      expect(verschoben, [(1, 'Tausch')], reason: 'eine einzelne Karte braucht keine Mengenfrage');
      expect(wo(), [('Nami', 'tausch'), ('Nami', 'tausch')]);

      await aufbauen(tester, [e(nami, 9), e(nami, 5, ordner: 'tausch')]);
      await tester.longPress(find.text('Nami'));
      await tester.pumpAndSettle();
      await tippe(tester, find.text('Verschieben'));
      await tippe(tester, find.text('In einen neuen Ordner'));
      expect(find.text('aus „Meine Sammlung"'), findsOneWidget);
      expect(find.text('aus „Tausch"'), findsOneWidget);
      await tippe(tester, find.text('2 Karten verschieben'));
      expect(wo(), [('Nami', 'binder'), ('Nami', 'binder')]);
    });

    testWidgets('neuer Ordner: abgebrochen bleibt alles, auch die Auswahl', (tester) async {
      await aufbauen(tester, [e(nami, 4)]);
      await tester.longPress(find.text('Nami'));
      await tester.pumpAndSettle();
      neuerOrdner = null;
      await tippe(tester, find.text('Verschieben'));
      await tippe(tester, find.text('In einen neuen Ordner'));
      expect(verschoben, isEmpty);
      expect(find.text('1 ausgewählt'), findsOneWidget);
      neuerOrdner = 'Binder';
      await tippe(tester, find.text('Verschieben'));
      await tippe(tester, find.text('In einen neuen Ordner'));
      expect(verschoben, [(1, 'Binder')]);
    });

    testWidgets('Kartenblatt: je Ordner eine Zeile, das Blatt schliesst sich danach', (tester) async {
      await aufbauen(tester, [e(nami, 9), e(nami, 5, ordner: 'tausch'), e(nami, 4, ordner: 'tausch')]);
      await tippe(tester, find.text('Nami'));
      expect(find.text('1× Meine Sammlung'), findsOneWidget);
      expect(find.text('2× Tausch'), findsOneWidget);
      await tippe(tester, find.byKey(const ValueKey('verschieben-tausch')));
      await tippe(tester, find.byKey(const ValueKey('ziel-default')));
      await tippe(tester, find.byTooltip('Eine weniger'));
      await tippe(tester, find.text('1 Karte verschieben'));
      expect(wo().map((x) => x.$2), ['default', 'default', 'tausch'], reason: 'zuerst die neueste');
      expect(find.text('In deiner Sammlung'), findsNothing);
    });

    testWidgets('grosse Schrift: Auswahl, Zielwahl und Mengenfrage passen auf 360 dp', (tester) async {
      const lang = Angaben(sprache: Sprache.zhs, zustand: Zustand.nm, tausch: true);
      await aufbauen(tester, [for (var i = 0; i < 12; i++) e(nami, 12 + i, angaben: lang), e(nami, 3, ordner: 'tausch')], schrift: 1.4);
      await tippe(tester, find.text('Nami'));
      expect(tester.takeException(), isNull, reason: 'Kartenblatt');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Nami'));
      await tester.pumpAndSettle();
      expect(find.text('13 Karten entfernen'), findsOneWidget);
      await tippe(tester, find.text('Verschieben'));
      await tippe(tester, find.text('In einen neuen Ordner'));
      expect(tester.takeException(), isNull);
      await tippe(tester, find.text('13 Karten verschieben'));
      expect(verschoben, [(13, 'Binder')]);
    });
  });

  testWidgets('leere Sammlung fuehrt zum Scanner, ein leerer Ordner zum Verschieben', (tester) async {
    await aufbauen(tester, []);
    expect(find.textContaining('Noch keine Karten in deiner Sammlung'), findsOneWidget);
    await tester.tap(find.text('Karten scannen'));
    expect(scannerGeoeffnet, 1);
    await aufbauen(tester, [e(nami, 4)]);
    await ordnerWaehlen(tester, 'Tausch');
    expect(find.textContaining('„Auswählen", dann „Verschieben"'), findsOneWidget);
    expect(find.text('Karten scannen'), findsNothing);
  });

  testWidgets('solange die Sammlung geladen wird, steht nirgends, sie sei leer', (tester) async {
    await aufbauen(tester, [], laedt: true);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('Noch keine Karten'), findsNothing);
  });

  testWidgets('geloeschte Karten sind auch bei leerer Sammlung erreichbar', (tester) async {
    await aufbauen(tester, [], geloescht: 4);
    await tester.tap(find.text('Gelöschte Karten ansehen (4)'));
    expect(geloeschteGeoeffnet, 1);
    await tester.tap(find.byTooltip('Mehr'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelöschte Karten'));
    await tester.pumpAndSettle();
    expect(geloeschteGeoeffnet, 2);
  });

  testWidgets('grosse Schrift laeuft nirgends ueber', (tester) async {
    await aufbauen(tester, [e(nami, 4), e(nami, 3), e(zoro, 2)], geloescht: 12, schrift: 1.4);
    await tester.tap(find.text('Nami'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Kartenblatt');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Nami'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 Karten entfernen'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('Sprache, Zustand, Tauschen', () {
    setUpAll(echteSchriftLaden);
    const deutsch = Angaben(sprache: Sprache.de, zustand: Zustand.nm);

    testWidgets('Kartenblatt: gleiche Exemplare je eine Zeile, Pfeil setzt auf die Tauschliste', (tester) async {
      await aufbauen(tester, [e(nami, 9, angaben: deutsch), e(nami, 5, angaben: deutsch), e(nami, 1)]);
      await tester.tap(find.text('Nami'));
      await tester.pumpAndSettle();
      expect(find.text('Deutsch · NM'), findsOneWidget);
      expect(find.text('Sprache und Zustand angeben'), findsOneWidget);
      expect(find.text('2×'), findsOneWidget);
      await tester.tap(find.byTooltip('Auf die Tauschliste').first);
      await tester.pumpAndSettle();
      expect(bestand.map((x) => x.angaben.tausch), [true, true, false]);
      expect(find.text('zum Tauschen'), findsOneWidget);
      await tester.tap(find.byTooltip('Von der Tauschliste nehmen'));
      await tester.pumpAndSettle();
      expect(bestand.any((x) => x.angaben.tausch), isFalse);
    });

    testWidgets('Kartenblatt: nur eines von dreien aendern, danach genau dieses entfernen', (tester) async {
      final neu = e(nami, 9), mitte = e(nami, 5), alt = e(nami, 1);
      await aufbauen(tester, [neu, mitte, alt]);
      await tester.tap(find.text('Nami'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sprache und Zustand angeben'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Japanisch'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tester.ensureVisible(find.byTooltip('Eine weniger'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Eine weniger'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Übernehmen'));
      await tester.pumpAndSettle();
      expect(bestand.map((x) => x.angaben.sprache), [Sprache.ja, null, null]);
      expect(find.text('Japanisch'), findsOneWidget, reason: 'das Kartenblatt zeigt die neue Zeile');

      await tester.tap(find.text('Japanisch'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Entfernen'));
      await tester.pumpAndSettle();
      expect(entfernt.single.single.angaben.sprache, Sprache.ja);
      expect(bestand, [mitte, alt]);
      expect(find.text('In deiner Sammlung'), findsOneWidget, reason: 'zwei sind noch da');
    });

    testWidgets('mehrere zusammen: Sprache setzen, der Zustand bleibt je Karte', (tester) async {
      await aufbauen(tester, [e(zoro, 5, angaben: const Angaben(zustand: Zustand.gd)), e(nami, 4, angaben: deutsch)]);
      await tester.longPress(find.text('Zoro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sprache, Zustand'));
      await tester.pumpAndSettle();
      expect(find.text('Zustand · verschieden, bleibt so'), findsOneWidget);
      await tester.tap(find.text('Englisch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Übernehmen'));
      await tester.pumpAndSettle();
      expect(bestand.map((x) => x.angaben.kurz), ['Englisch · GD', 'Englisch · NM']);
      expect(find.textContaining('ausgewählt'), findsNothing);
    });

    testWidgets('mehrere anbieten: gefragt wird nach der Anzahl, schon Angebotene zaehlen mit', (tester) async {
      await aufbauen(tester, [e(nami, 9), e(nami, 5, angaben: const Angaben(tausch: true)), e(nami, 1), e(zoro, 4)]);
      expect(find.text('Tauschliste · 1'), findsOneWidget);
      await tester.longPress(find.text('Zoro'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zum Tauschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Eine weniger'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3 Karten anbieten'));
      await tester.pumpAndSettle();
      expect(bestand.map((x) => (x.card.name, x.angaben.tausch)),
          [('Nami', true), ('Nami', true), ('Nami', false), ('Zoro', true)]);
      expect(entfernt, isEmpty);
      expect(find.text('3 Karten auf der Tauschliste.'), findsOneWidget);
      await tester.tap(find.text('Ansehen'));
      expect(tauschlisteGeoeffnet, 1);
    });

    testWidgets('stehen alle markierten schon darauf, nimmt der Knopf sie herunter', (tester) async {
      await aufbauen(tester, [e(nami, 9, angaben: deutsch.mitTausch(true)), e(zoro, 4)]);
      await tester.longPress(find.text('Nami'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nicht tauschen'));
      await tester.pumpAndSettle();
      expect(bestand.first.angaben, deutsch);
      expect(find.text('1 Karte von der Tauschliste genommen.'), findsOneWidget);
    });

    testWidgets('grosse Schrift: Kartenblatt, Auswahl und Leiste passen auf 360 dp', (tester) async {
      const lang = Angaben(sprache: Sprache.zhs, zustand: Zustand.nm, tausch: true);
      await aufbauen(tester, [e(nami, 4, angaben: lang), e(nami, 3), e(zoro, 2)], schrift: 1.4);
      await tester.tap(find.text('Nami'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Kartenblatt');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Nami'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Auswahl');
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 780), textScaler: TextScaler.linear(1.4)),
          child: Scaffold(
            body: Center(
              child: ZuletztGescannt(
                karte: karte('OP12-061', 'Donquixote Rosinante mit langem Namen'),
                anzahl: 12,
                onPlus: () {},
                onMinus: () {},
                onSchliessen: () {},
                onAusgabe: () {},
                angaben: lang,
                onAngaben: () => tauschlisteGeoeffnet++,
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull, reason: 'Leiste');
      await tester.tap(find.byTooltip('Sprache und Zustand ändern'));
      expect(tauschlisteGeoeffnet, 1);
    });
  });

  testWidgets('Leiste im Scanner: Plus, Minus, Ausblenden', (tester) async {
    for (final schrift in [1.0, 1.4]) {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final getan = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(schrift)),
          child: Scaffold(
            body: Center(
              child: ZuletztGescannt(
                karte: karte('OP12-061', 'Donquixote Rosinante mit langem Namen'),
                anzahl: 12,
                onPlus: () => getan.add('plus'),
                onMinus: () => getan.add('minus'),
                onSchliessen: () => getan.add('zu'),
              ),
            ),
          ),
        ),
      ));
      expect(find.text('×12'), findsOneWidget);
      await tester.tap(find.byTooltip('Noch eine gleiche Karte'));
      await tester.tap(find.byTooltip('Eine wieder entfernen'));
      await tester.tap(find.byTooltip('Ausblenden'));
      expect(getan, ['plus', 'minus', 'zu']);
    }
  });
}
