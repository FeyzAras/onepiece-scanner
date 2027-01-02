import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/collection_export.dart';
import 'package:onepiece_scanner/collection_import.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/ordner_logik.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seit v0.24 hat die Sammlung keine Obergrenze mehr. 20.000 Karten muessen vollstaendig durch
/// Speichern, Laden, Export und Import kommen - und die Ansicht darf dabei nicht haengen.
void main() {
  const n = 20000;
  final matcher = CardMatcher.ausJson(File('assets/cards.json').readAsStringSync());
  final karten = matcher.cards;
  const ordner = [ScanFolder(id: 'default', name: 'Meine Sammlung'), ScanFolder(id: 'tausch', name: 'Tausch "Börse"')];

  final sammlung = [
    for (var i = 0; i < n; i++)
      CollectionEntry(
        card: karten[(i * 7919) % karten.length],
        folderId: i % 5 == 0 ? 'tausch' : 'default',
        auchIn: i % 50 == 1 ? const ['tausch'] : const [],
        how: 'number',
        at: DateTime(2026).add(Duration(minutes: n - i)),
        angaben: i % 3 == 0 ? const Angaben(sprache: Sprache.de, zustand: Zustand.nm) : Angaben.leer,
      ),
  ];
  CollectionState zustand() => CollectionState(
        folders: ordner,
        activeFolderId: 'default',
        scans: [for (final e in sammlung) e.toStored()],
        deleted: [
          for (final e in sammlung.take(3))
            GeloeschteKarte(scan: e.toStored(), ordnerName: 'Tausch "Börse"', geloeschtAm: DateTime(2027, 1, 2)),
        ],
        wishlist: const {'OP01-016': 2},
      );

  test('speichern und laden: nichts fehlt, auch wenn im Hintergrund gelesen wird', () async {
    SharedPreferences.setMockInitialValues({});
    await CollectionStore.save(zustand());
    final roh = (await CollectionStore.exportRaw())!;
    expect(roh.length, greaterThan(300000), reason: 'sonst laeuft der Hintergrund gar nicht');
    final wieder = await CollectionStore.load();
    expect(wieder.scans, hasLength(n));
    expect(jsonEncode([for (final s in wieder.scans) s.toJson()]), jsonEncode([for (final e in sammlung) e.toStored().toJson()]));
    expect(wieder.deleted.map((g) => g.ordnerName), everyElement('Tausch "Börse"'));
    expect(wieder.wishlist, {'OP01-016': 2});
    expect(CollectionStore.encode(wieder), roh, reason: 'noch einmal gespeichert, steht genau dasselbe da');
    expect(await CollectionStore.kartenJeSpiel(), {'op': n});
  });

  test('als Tabelle hinaus und wieder herein: gleiche Anzahl, Ordner und Angaben', () {
    final namen = {for (final o in ordner) o.id: o.name};
    for (final ordnung in ExportOrdnung.values) {
      final csv =
          CollectionExport.buildCsv(entries: sammlung, priceOf: (_) => 1, folderName: (id) => namen[id]!, ordnung: ordnung);
      final r = CollectionImport.read(csv, matcher: matcher);
      expect(r.fehler, isEmpty);
      expect(r.kartenAnzahl, n);
      int zahl(bool Function(ImportRow) nur) => r.treffer.where(nur).fold(0, (s, z) => s + z.anzahl);
      expect(zahl((z) => z.ordnerId == 'tausch'), sammlung.where((e) => e.folderId == 'tausch').length);
      expect(zahl((z) => z.angaben.zustand == Zustand.nm), sammlung.where((e) => e.angaben.zustand == Zustand.nm).length);
    }
  });

  test('auch in der Cardmarket-Datei und der Wunschliste fehlt keine', () {
    final csv = CollectionExport.buildCardmarketCsv(entries: sammlung, priceOf: (_) => 1, versionVon: (_) => null);
    expect(CollectionImport.read(csv, matcher: matcher).kartenAnzahl, n);
    final text = CollectionExport.buildWunschliste(sammlung);
    expect(text.split('\n').fold(0, (s, z) => s + int.parse(z.split('x').first)), n);
  });

  test('die Sicherungsdatei laesst sich wieder einlesen', () async {
    SharedPreferences.setMockInitialValues({});
    await CollectionStore.save(zustand());
    final datei = CollectionExport.buildBackupJson((await CollectionStore.exportRaw())!);
    final r = CollectionImport.read(datei, matcher: matcher);
    expect(r.format, ImportFormat.sicherung);
    expect(r.kartenAnzahl, n);
    expect(CollectionStore.parse(r.sicherungRoh!)!.scans, hasLength(n));
  });

  test('einen Ordner durch eine Liste ersetzen, wenn Karten auch in anderen Ordnern stehen', () {
    final doppelt = [for (final e in sammlung.take(5000)) e.mit(ordner: ['default', 'tausch'])];
    final zeilen = [
      for (final e in sammlung.take(5000)) (card: e.card, folder: 'tausch', anzahl: 1, angaben: e.angaben),
    ];
    final u = Stopwatch()..start();
    ordnerErsetzen(doppelt, {'tausch'}, zeilen);
    expect(u.elapsed, lessThan(const Duration(seconds: 3)));
  });

  testWidgets('alle markieren: die Ansicht bleibt fluessig', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CollectionView(
          entries: sammlung,
          folders: ordner,
          onEntfernen: (_, _) {},
          onVerschieben: (_, _, _) {},
          onKopieren: (_, _, {required weitere}) {},
          onNeuerOrdner: () async => null,
          onEinsDazu: (_, _) {},
          onAngaben: (_) {},
          onSwitchArtwork: (_, _, {wahlZuruecksetzen = false}) {},
          variantsOf: (c) => [c],
          onManageFolders: () {},
          onImport: () {},
          priceOf: (_) => 1,
          versionenVon: (_) => const [],
          wahlVon: (_) => null,
          onWaehleVersion: (_, _) {},
          priceAsOf: '',
        ),
      ),
    ));
    await tester.longPress(find.byType(GridView).first, warnIfMissed: false);
    await tester.pump();
    final u = Stopwatch()..start();
    await tester.tap(find.text('Alle'));
    await tester.pump();
    // Bis v0.23 dauerte das auf dem PC fuenf Sekunden, jetzt rund eine Zehntelsekunde
    expect(u.elapsed, lessThan(const Duration(seconds: 2)));
    expect(find.textContaining('ausgewählt'), findsOneWidget);
  });
}
