import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/anzahl_regler.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/ordner_logik.dart';

import 'hilfe/schrift.dart';

/// Mehrere Karten auf einmal entfernen und Exemplare mit Plus und Minus - in Handygroesse.
void main() {
  OpCard karte(String id, String name) =>
      OpCard(id: id, baseId: id, alt: false, name: name, rarity: 'R', cardType: 'CHARACTER', effect: '');
  final zoro = karte('OP01-025', 'Zoro');
  final nami = karte('OP01-016', 'Nami');
  final luffy = karte('OP01-003', 'Luffy');

  CollectionEntry e(OpCard k, int tag,
          {String ordner = 'default', List<String> auch = const [], Angaben angaben = Angaben.leer}) =>
      CollectionEntry(
          card: k, folderId: ordner, auchIn: auch, how: 'number', at: DateTime(2026, 12, tag), angaben: angaben);

  late List<CollectionEntry> bestand;
  late List<List<CollectionEntry>> entfernt;
  late List<ScanFolder> ordner;
  late List<(int, String)> verschoben;
  late List<(int, String, bool)> kopiert;
  late List<String?> ausOrdner;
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
    kopiert = [];
    ausOrdner = [];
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
            onVerschieben: (l, ziel, von) => setState(() {
              verschoben.add((l.length, ziel.name));
              ordnerAendern(bestand, l, (e) => ordnerUmgehaengt(e.ordner, von: von, nach: ziel.id));
            }),
            onKopieren: (l, ziel, {required bool weitere}) => setState(() {
              kopiert.add((l.length, ziel.name, weitere));
              weitere
                  ? bestand.insertAll(0, [for (final x in l) x.mit(ordner: [ziel.id])])
                  : ordnerAendern(bestand, l, (e) => ordnerDazu(e.ordner, ziel.id));
            }),
            onNeuerOrdner: () async {
              final name = neuerOrdner;
              if (name == null) return null;
              final neu = ScanFolder(id: name.toLowerCase(), name: name);
              setState(() => ordner = [...ordner, neu]);
              return neu;
            },
            onEntfernen: (l, aus) => setState(() {
              entfernt.add(l);
              ausOrdner.add(aus);
              bestand.removeWhere((x) => !bleibtAnderswo(x, aus) && l.any((y) => identical(x, y)));
              if (aus != null) ordnerAendern(bestand, l, (e) => ordnerOhne(e.ordner, {aus}));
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

  group('Kopieren', () {
    setUpAll(echteSchriftLaden);
    Future<void> tippe(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> markieren(WidgetTester tester, String name) async {
      await tester.longPress(find.text(name));
      await tester.pumpAndSettle();
    }

    List<(String, String)> wo() => [for (final x in bestand) (x.card.name, x.ordner.join('+'))];
    final zeichen = find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == 'steht in mehreren Ordnern');

    testWidgets('gefragt wird immer; "nur einmal" laesst die Anzahl stehen und setzt das Zeichen', (tester) async {
      await aufbauen(tester, [e(zoro, 5), e(nami, 4)]);
      expect(zeichen, findsNothing);
      await markieren(tester, 'Zoro');
      await tippe(tester, find.text('Kopieren'));
      expect(find.text('Wohin kopieren?'), findsOneWidget);
      expect(find.text('Hier liegt sie schon'), findsOneWidget);
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      expect(find.text('Nach „Tausch" kopieren'), findsOneWidget);
      expect(kopiert, isEmpty, reason: 'ohne Antwort passiert nichts');
      await tippe(tester, find.text('Nur einmal zählen'));
      expect(kopiert, [(1, 'Tausch', false)]);
      expect(wo(), [('Zoro', 'default+tausch'), ('Nami', 'default')]);
      expect(find.textContaining('ausgewählt'), findsNothing, reason: 'die Auswahl ist beendet');
      expect(zeichen, findsOneWidget);
      expect(find.textContaining('Karten · 2 verschiedene', findRichText: true), findsOneWidget);

      await ordnerWaehlen(tester, 'Tausch');
      expect(find.text('Zoro'), findsOneWidget, reason: 'sie steht auch hier');
      expect(find.text('Nami'), findsNothing);
    });

    testWidgets('"als weitere Karte": neue Karte ohne Zeichen', (tester) async {
      await aufbauen(tester, [e(zoro, 5)]);
      await markieren(tester, 'Zoro');
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      await tippe(tester, find.text('Als weitere Karte zählen'));
      expect(kopiert, [(1, 'Tausch', true)]);
      expect(wo(), [('Zoro', 'tausch'), ('Zoro', 'default')]);
      expect(zeichen, findsNothing);
      expect(find.text('×2'), findsOneWidget);
    });

    testWidgets('mehrere: Anzahl je Karte im selben Blatt; Abbrechen aendert nichts', (tester) async {
      await aufbauen(tester, [e(nami, 9), e(nami, 5), e(nami, 4), e(zoro, 3)]);
      await markieren(tester, 'Nami');
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      await tippe(tester, find.text('Abbrechen'));
      expect(kopiert, isEmpty);
      expect(find.text('1 ausgewählt'), findsOneWidget);
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      await tippe(tester, find.byTooltip('Eine weniger'));
      expect(find.text('Als 2 weitere Karten zählen'), findsOneWidget);
      await tippe(tester, find.text('Nur einmal zählen'));
      expect(wo().map((x) => x.$2), ['default+tausch', 'default+tausch', 'default', 'default']);
      // Erneut kopieren: Zur Wahl steht nur noch, was dort nicht liegt
      await markieren(tester, 'Nami');
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      await tippe(tester, find.text('Als weitere Karte zählen'));
      expect(kopiert.last, (1, 'Tausch', true));
    });

    testWidgets('bei null gewaehlten Karten laesst sich nichts antippen', (tester) async {
      await aufbauen(tester, [e(nami, 9), e(nami, 5)]);
      await markieren(tester, 'Nami');
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.byKey(const ValueKey('ziel-tausch')));
      await tippe(tester, find.byTooltip('Eine weniger'));
      await tippe(tester, find.byTooltip('Eine weniger'));
      await tippe(tester, find.text('Nur einmal zählen'));
      expect(kopiert, isEmpty);
      expect(find.text('Nach „Tausch" kopieren'), findsOneWidget, reason: 'das Blatt bleibt offen');
    });

    testWidgets('in einen neuen Ordner', (tester) async {
      await aufbauen(tester, [e(zoro, 5)]);
      await markieren(tester, 'Zoro');
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.text('In einen neuen Ordner'));
      expect(find.text('In einen neuen Ordner kopieren'), findsOneWidget);
      await tippe(tester, find.text('Nur einmal zählen'));
      expect(wo().single.$2, 'default+binder');
    });

    testWidgets('Entfernen im Ordner nimmt sie nur dort heraus, unter "Alle Ordner" ganz', (tester) async {
      await aufbauen(tester, [e(zoro, 5, auch: ['tausch']), e(nami, 4, ordner: 'tausch')]);
      await ordnerWaehlen(tester, 'Tausch');
      await markieren(tester, 'Zoro');
      await tippe(tester, find.text('1 Karte entfernen'));
      expect(find.text('Aus „Tausch" nehmen'), findsOneWidget);
      expect(find.textContaining('Gelöschte Karten'), findsNothing);
      await tippe(tester, find.text('1 Karte herausnehmen'));
      expect(ausOrdner, ['tausch']);
      expect(wo(), [('Zoro', 'default'), ('Nami', 'tausch')]);

      await aufbauen(tester, [e(zoro, 5, auch: ['tausch']), e(nami, 4, ordner: 'tausch')]);
      await ordnerWaehlen(tester, 'Alle Ordner');
      await markieren(tester, 'Zoro');
      await tippe(tester, find.text('1 Karte entfernen'));
      expect(find.textContaining('Karten in mehreren Ordnern verschwinden aus allen'), findsOneWidget);
      expect(find.text('in „Meine Sammlung" und „Tausch"'), findsOneWidget);
      await tippe(tester, find.text('1 Karte entfernen').last);
      expect(ausOrdner, [null]);
      expect(wo(), [('Nami', 'tausch')]);
    });

    testWidgets('gemischt: kopierte und einfache stehen getrennt, damit klar ist, welche geht', (tester) async {
      await aufbauen(tester, [e(nami, 9, ordner: 'tausch', auch: ['default']), e(nami, 5, ordner: 'tausch')]);
      await ordnerWaehlen(tester, 'Tausch');
      await markieren(tester, 'Nami');
      await tippe(tester, find.text('2 Karten entfernen'));
      expect(find.text('in „Tausch" und „Meine Sammlung"'), findsOneWidget);
      expect(find.textContaining('verlassen nur „Tausch"'), findsOneWidget);
      await tippe(tester, find.byTooltip('Eine weniger').last);
      await tippe(tester, find.text('1 Karte entfernen').last);
      expect(wo().map((x) => x.$2), ['default', 'tausch']);
    });

    testWidgets('Verschieben: im Ordner zieht nur dieser um, unter "Alle Ordner" bleibt nur das Ziel', (tester) async {
      await aufbauen(tester, [e(zoro, 5, auch: ['tausch'])]);
      ordner = [...ordner, const ScanFolder(id: 'binder', name: 'Binder')];
      await ordnerWaehlen(tester, 'Tausch');
      await markieren(tester, 'Zoro');
      await tippe(tester, find.text('Verschieben'));
      expect(find.textContaining('liegen danach nur noch im neuen'), findsNothing);
      await tippe(tester, find.byKey(const ValueKey('ziel-default')));
      expect(wo().single.$2, 'default', reason: 'dort stand sie schon, also bleibt nur der eine');

      await aufbauen(tester, [e(zoro, 5, auch: ['tausch'])]);
      await ordnerWaehlen(tester, 'Alle Ordner');
      await markieren(tester, 'Zoro');
      await tippe(tester, find.text('Verschieben'));
      expect(find.textContaining('liegen danach nur noch im neuen'), findsOneWidget);
      await tippe(tester, find.text('In einen neuen Ordner'));
      expect(wo().single.$2, 'binder');
      expect(zeichen, findsNothing);
    });

    testWidgets('Kartenblatt: sagt, wo sie noch steht, und nimmt sie aus einem Ordner', (tester) async {
      await aufbauen(tester, [e(zoro, 5, auch: ['tausch'])]);
      await tippe(tester, find.text('Zoro'));
      expect(find.text('×1'), findsOneWidget, reason: 'sie zaehlt einmal');
      expect(find.textContaining('Dieselbe Karte steht in „Meine Sammlung" und „Tausch" und zählt einmal'), findsOneWidget);
      await tippe(tester, find.byKey(const ValueKey('heraus-default')));
      expect(ausOrdner, ['default']);
      expect(wo().single.$2, 'tausch');

      await tippe(tester, find.text('Zoro'));
      expect(find.textContaining('Dieselbe Karte'), findsNothing);
      expect(find.byKey(const ValueKey('heraus-tausch')), findsNothing, reason: 'hier hilft nur Entfernen');
      await tippe(tester, find.byKey(const ValueKey('kopieren-tausch')));
      await tippe(tester, find.byKey(const ValueKey('ziel-default')));
      await tippe(tester, find.text('Nur einmal zählen'));
      expect(wo().single.$2, 'tausch+default');
      expect(find.text('In deiner Sammlung'), findsNothing, reason: 'das Blatt ist zu');

      await ordnerWaehlen(tester, 'Tausch');
      await tippe(tester, find.text('Zoro'));
      expect(find.textContaining('Dieselbe Karte steht auch in „Meine Sammlung"'), findsOneWidget);
      expect(find.byKey(const ValueKey('kopieren-default')), findsNothing, reason: 'es geht um den gewaehlten Ordner');
      await tippe(tester, find.text('Aus Ordner nehmen'));
      expect(wo().single.$2, 'default');
    });

    testWidgets('grosse Schrift: Leiste, Blaetter und Kartenblatt passen auf 360 dp', (tester) async {
      const lang = Angaben(sprache: Sprache.zhs, zustand: Zustand.nm, tausch: true);
      await aufbauen(
          tester, [for (var i = 0; i < 12; i++) e(nami, 12 + i, auch: ['tausch'], angaben: lang), e(nami, 3)], schrift: 1.4);
      await tippe(tester, find.text('Nami'));
      expect(find.byKey(const ValueKey('heraus-tausch')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'Kartenblatt');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await markieren(tester, 'Nami');
      await tippe(tester, find.text('Kopieren'));
      await tippe(tester, find.text('In einen neuen Ordner'));
      expect(tester.takeException(), isNull, reason: 'Mengen und Antworten');
      await tippe(tester, find.text('Als 13 weitere Karten zählen'));
      expect(kopiert, [(13, 'Binder', true)]);
      await markieren(tester, 'Nami');
      await tippe(tester, find.text('26 Karten entfernen'));
      expect(tester.takeException(), isNull, reason: 'Entfernen');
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
