import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/geloescht.dart';
import 'package:onepiece_scanner/geloescht_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Der Verlauf der geloeschten Karten: merken, zurueckholen, speichern, anzeigen.
void main() {
  StoredScan scan(String id, {String ordner = 'default', int tag = 1}) =>
      StoredScan(cardId: id, folderId: ordner, how: 'number', at: DateTime(2026, 12, tag));
  String ordnerName(String id) => id == 'default' ? 'Meine Sammlung' : 'Tausch';

  group('Verlauf', () {
    test('zusammen Entferntes bildet eine Gruppe, Neuestes steht vorn', () {
      final g = GeloeschteKarten();
      g.aufnehmen([scan('OP01-001')], ordnerName, jetzt: DateTime(2026, 12, 26, 10));
      g.aufnehmen([scan('OP01-002'), scan('OP01-002'), scan('OP01-003')], ordnerName, jetzt: DateTime(2026, 12, 26, 11));
      expect(g.gruppen.map((x) => x.length), [3, 1]);
      expect(g.karten.first.scan.cardId, 'OP01-002');
      expect(g.karten.first.ordnerName, 'Meine Sammlung');
    });

    test('zweimal Entfernen in derselben Millisekunde bleibt zweimal', () {
      final g = GeloeschteKarten();
      final jetzt = DateTime(2026, 12, 26, 10);
      g.aufnehmen([scan('OP01-001')], ordnerName, jetzt: jetzt);
      g.aufnehmen([scan('OP01-002')], ordnerName, jetzt: jetzt);
      expect(g.gruppen, hasLength(2));
    });

    test('nichts entfernt - keine Gruppe und keine Meldung', () {
      var gemeldet = 0;
      final g = GeloeschteKarten()..addListener(() => gemeldet++);
      expect(g.aufnehmen(const [], ordnerName), isEmpty);
      expect(gemeldet, 0);
    });

    test('mehr als 10.000: die aeltesten fallen heraus, Rueckgaengig kennt trotzdem alle', () {
      final g = GeloeschteKarten();
      g.aufnehmen([scan('ALT')], ordnerName, jetzt: DateTime(2026, 1, 1));
      final weg = g.aufnehmen([for (var i = 0; i < 10200; i++) scan('OP01-$i')], ordnerName);
      expect(GeloeschteKarten.hoechstens, 10000);
      expect(g.anzahl, 10000);
      expect(g.karten.any((k) => k.scan.cardId == 'ALT'), isFalse);
      expect(weg, hasLength(10200));
    });

    test('entnehmen trifft genau die gemeinten Eintraege, nicht gleiche Karten', () {
      final g = GeloeschteKarten();
      final erste = g.aufnehmen([scan('OP01-001')], ordnerName, jetzt: DateTime(2026, 12, 1));
      g.aufnehmen([scan('OP01-001')], ordnerName, jetzt: DateTime(2026, 12, 2));
      g.entnehmen(erste);
      expect(g.karten.single.geloeschtAm, DateTime(2026, 12, 2));
    });
  });

  group('Zurueckholen', () {
    GeloeschteKarte weg(StoredScan s, String name) =>
        GeloeschteKarte(scan: s, ordnerName: name, geloeschtAm: DateTime(2026, 12, 26));
    const standard = ScanFolder(id: 'default', name: 'Meine Sammlung');

    test('Ordner vorhanden: genau dorthin, Zeit und Art bleiben', () {
      final plan = wiederherstellungsPlan([weg(scan('OP01-001', tag: 7), 'Meine Sammlung')], const [standard],
          ausweichOrdner: 'default');
      expect(plan.ordner, hasLength(1));
      expect(plan.scans.single.folderId, 'default');
      expect(plan.scans.single.at, DateTime(2026, 12, 7));
      expect(plan.scans.single.how, 'number');
    });

    test('Ordner geloescht: er wird einmal neu angelegt', () {
      final plan = wiederherstellungsPlan(
          [weg(scan('OP01-001', ordner: 'x'), 'Tausch'), weg(scan('OP01-002', ordner: 'x'), 'Tausch')], const [standard],
          ausweichOrdner: 'default');
      expect(plan.ordner.map((f) => (f.id, f.name)), [('default', 'Meine Sammlung'), ('x', 'Tausch')]);
      expect(plan.scans.map((s) => s.folderId), ['x', 'x']);
    });

    test('Ordner geloescht und gleichnamig neu angelegt: die Karten kommen in den neuen', () {
      final plan = wiederherstellungsPlan(
          [weg(scan('OP01-001', ordner: 'x'), 'Tausch')], const [standard, ScanFolder(id: 'y', name: 'tausch')],
          ausweichOrdner: 'default');
      expect(plan.ordner, hasLength(2));
      expect(plan.scans.single.folderId, 'y');
    });

    test('Ordner ohne bekannten Namen: Ausweichordner', () {
      final plan =
          wiederherstellungsPlan([weg(scan('OP01-001', ordner: 'x'), '')], const [standard], ausweichOrdner: 'default');
      expect(plan.scans.single.folderId, 'default');
    });

    test('jede Karte kommt an ihren zeitlichen Platz', () {
      final liste = [9, 7, 7, 3];
      nachZeitEinsetzen(liste, [5, 10, 1], (t) => DateTime(2026, 12, t));
      expect(liste, [10, 9, 7, 7, 5, 3, 1]);

      // Was schon da ist, behaelt seine Reihenfolge, auch wenn sie nicht nach der Zeit geht
      final eigene = [3, 9, 7];
      nachZeitEinsetzen(eigene, [8], (t) => DateTime(2026, 12, t));
      expect(eigene.where((t) => t != 8), [3, 9, 7]);
      expect(eigene, hasLength(4));

      final leer = <int>[];
      nachZeitEinsetzen(leer, [2, 5], (t) => DateTime(2026, 12, t));
      expect(leer, [5, 2]);
      nachZeitEinsetzen(leer, const <int>[], (t) => DateTime(2026, 12, t));
      expect(leer, [5, 2]);
    });
  });

  group('Speichern', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('der Verlauf liegt im selben Datensatz und uebersteht das Laden', () async {
      final g = GeloeschteKarten()..aufnehmen([scan('OP01-001', ordner: 'x', tag: 5)], ordnerName);
      await CollectionStore.save(CollectionState(
        folders: const [ScanFolder(id: 'default', name: 'Meine Sammlung')],
        activeFolderId: 'default',
        scans: const [],
        deleted: g.karten,
      ));
      final geladen = (await CollectionStore.load()).deleted.single;
      expect(geladen.scan.cardId, 'OP01-001');
      expect(geladen.scan.folderId, 'x');
      expect(geladen.scan.at, DateTime(2026, 12, 5));
      expect(geladen.ordnerName, 'Tausch');
      expect(geladen.geloeschtAm, g.karten.single.geloeschtAm);
    });

    test('Staende ohne Verlauf und kaputte Eintraege lassen die Sammlung heil', () {
      final alt = CollectionStore.parse('{"v":2,"folders":[],"scans":[{"id":"OP01-001","at":1}]}')!;
      expect(alt.deleted, isEmpty);
      expect(alt.scans, hasLength(1));
      final kaputt = CollectionStore.parse(jsonEncode({
        'scans': [
          {'id': 'OP01-001', 'at': 1}
        ],
        'deleted': [
          7,
          {'id': 5, 'weg': 1},
          {'id': 'OP01-002'},
          {'id': 'OP01-003', 'folder': 9, 'weg': 1},
          {'id': 'OP01-004', 'weg': 1000},
        ],
      }))!;
      expect(kaputt.scans, hasLength(1));
      expect(kaputt.deleted.single.scan.cardId, 'OP01-004');
      expect(CollectionStore.parse('{"scans":[],"deleted":"x"}')!.deleted, isEmpty);
    });
  });

  group('Seite "Gelöschte Karten"', () {
    OpCard karte(String id) => OpCard(
        id: id, baseId: id, alt: false, name: 'Karte $id', rarity: 'R', cardType: 'CHARACTER', effect: '');

    Future<List<List<GeloeschteKarte>>> aufbauen(WidgetTester tester, GeloeschteKarten g) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final zurueck = <List<GeloeschteKarte>>[];
      await tester.pumpWidget(MaterialApp(
        home: GeloeschtSeite(
          geloescht: g,
          karteVon: (id) => id.startsWith('OP') ? karte(id) : null,
          onWiederherstellen: (k) {
            zurueck.add(k);
            g.entnehmen(k);
          },
          onLeeren: g.leeren,
        ),
      ));
      return zurueck;
    }

    testWidgets('gleiche Karten in einer Zeile, einzeln und als Gruppe zurueckholen', (tester) async {
      final g = GeloeschteKarten()
        ..aufnehmen([scan('OP01-001')], ordnerName, jetzt: DateTime(2026, 12, 25, 9, 5))
        ..aufnehmen([scan('OP01-002'), scan('OP01-002'), scan('XX-1', ordner: 'x')], ordnerName,
            jetzt: DateTime(2026, 12, 26, 15, 4));
      final zurueck = await aufbauen(tester, g);
      expect(find.text('26.12.2026, 15:04 · 3 Karten'), findsOneWidget);
      expect(find.text('25.12.2026, 09:05 · 1 Karte'), findsOneWidget);
      expect(find.text('2× Karte OP01-002'), findsOneWidget);
      expect(find.text('XX-1'), findsOneWidget, reason: 'im Katalog fehlende Karte steht mit ihrer Nummer da');
      expect(find.text('aus „Tausch"'), findsOneWidget);

      await tester.tap(find.byTooltip('Alle 2 zurückholen'));
      await tester.pumpAndSettle();
      expect(zurueck.single.map((k) => k.scan.cardId), ['OP01-002', 'OP01-002']);
      expect(find.text('2× Karte OP01-002'), findsNothing);
      expect(find.text('Karte OP01-001'), findsOneWidget);
    });

    testWidgets('eine ganze Gruppe zurueckholen', (tester) async {
      final g = GeloeschteKarten()..aufnehmen([scan('OP01-001'), scan('OP01-002')], ordnerName);
      final zurueck = await aufbauen(tester, g);
      await tester.tap(find.text('Alle zurückholen'));
      await tester.pumpAndSettle();
      expect(zurueck.single, hasLength(2));
      expect(find.textContaining('Noch nichts gelöscht'), findsOneWidget);
    });

    testWidgets('leeren fragt nach', (tester) async {
      final g = GeloeschteKarten()..aufnehmen([scan('OP01-001')], ordnerName);
      await aufbauen(tester, g);
      await tester.tap(find.byTooltip('Verlauf leeren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(g.anzahl, 1);
      await tester.tap(find.byTooltip('Verlauf leeren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leeren'));
      await tester.pumpAndSettle();
      expect(g.leer, isTrue);
    });
  });
}
