import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_export.dart';
import 'package:onepiece_scanner/collection_import.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/geloescht.dart';
import 'package:onepiece_scanner/ordner_logik.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Eine Karte in mehreren Ordnern: Sie bleibt ein Eintrag und zaehlt ueberall einmal.
void main() {
  OpCard karte(String id, [String name = 'Nami']) =>
      OpCard(id: id, baseId: id, alt: false, name: name, rarity: 'R', cardType: 'CHARACTER', effect: '');
  final nami = karte('OP01-016'), zoro = karte('OP01-025', 'Zoro');

  CollectionEntry e(OpCard k, List<String> ordner, {int tag = 5, Angaben angaben = Angaben.leer}) => CollectionEntry(
      card: k,
      folderId: ordner.first,
      auchIn: ordner.sublist(1),
      how: 'number',
      at: DateTime(2026, 12, tag),
      angaben: angaben);
  List<List<String>> wo(Iterable<CollectionEntry> l) => [for (final x in l) x.ordner];

  group('Ordner einer Karte', () {
    test('kopieren haengt an, aber nie doppelt', () {
      expect(ordnerDazu(['a'], 'b'), ['a', 'b']);
      expect(ordnerDazu(['a', 'b'], 'b'), ['a', 'b']);
    });

    test('verschieben tauscht nur den gewaehlten Ordner', () {
      expect(ordnerUmgehaengt(['a', 'b'], von: 'a', nach: 'c'), ['c', 'b']);
      expect(ordnerUmgehaengt(['a', 'b'], von: 'b', nach: 'c'), ['a', 'c']);
      expect(ordnerUmgehaengt(['a', 'b'], von: 'a', nach: 'b'), ['b'], reason: 'dort stand sie schon');
      expect(ordnerUmgehaengt(['a', 'b'], von: null, nach: 'c'), ['c'], reason: 'aus allen Ordnern');
      expect(ordnerUmgehaengt(['a'], von: 'a', nach: 'a'), ['a']);
    });

    test('entfernen: nur wer noch anderswo steht, bleibt', () {
      expect(ordnerOhne(['a', 'b'], {'a'}), ['b']);
      expect(ordnerOhne(['a'], {'a'}), isEmpty);
      expect(bleibtAnderswo(e(nami, ['a', 'b']), 'a'), isTrue);
      expect(bleibtAnderswo(e(nami, ['a', 'b']), null), isFalse, reason: '"Alle Ordner" meint die Karte selbst');
      expect(bleibtAnderswo(e(nami, ['a']), 'a'), isFalse);
      expect(bleibtAnderswo(e(nami, ['a', 'b']), 'c'), isFalse);
    });

    test('aendern und zurueck: Platz, Zeit und Angaben bleiben, gleiche Karten sind nicht gemeint', () {
      const ja = Angaben(sprache: Sprache.ja);
      final erste = e(nami, ['a'], angaben: ja), zweite = e(nami, ['a'], angaben: ja);
      final sammlung = [erste, zweite, e(zoro, ['a'])];
      final herkunft = ordnerAendern(sammlung, [zweite], (x) => ordnerDazu(x.ordner, 'b'));
      expect(wo(sammlung), [['a'], ['a', 'b'], ['a']]);
      expect(sammlung[1].angaben, ja);
      expect(sammlung[1].at, zweite.at);
      expect(identical(sammlung[0], erste), isTrue);
      expect(ordnerZurueck(sammlung, herkunft, {'a', 'b'}), 1);
      expect(wo(sammlung), [['a'], ['a'], ['a']]);
    });

    test('aendert sich nichts, gibt es auch nichts zurueckzunehmen', () {
      final sammlung = [e(nami, ['a', 'b'])];
      expect(ordnerAendern(sammlung, sammlung, (x) => ordnerDazu(x.ordner, 'b')), isEmpty);
    });

    test('zurueck in einen inzwischen geloeschten Ordner geht nicht, in den anderen schon', () {
      final sammlung = [e(nami, ['a', 'b']), e(zoro, ['a'])];
      final herkunft = ordnerAendern(List.of(sammlung), const [], (x) => x.ordner);
      expect(herkunft, isEmpty);
      final weg = ordnerAendern(sammlung, List.of(sammlung), (x) => ['c']);
      expect(ordnerZurueck(sammlung, weg, {'b', 'c'}), 1);
      expect(wo(sammlung), [['b'], ['c']]);
    });
  });

  group('Speichern', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('eine Sammlung ohne Kopien wird Zeichen fuer Zeichen wie bisher geschrieben', () {
      final json = {'id': 'OP01-016', 'folder': 'default', 'how': 'number', 'at': 1700, 'lang': 'ja'};
      final scan = StoredScan.fromJson(json)!;
      expect(scan.auchIn, isEmpty);
      expect(scan.toJson().containsKey('auch'), isFalse);
      final eintrag = CollectionEntry.ausScan(nami, scan);
      expect(jsonEncode(eintrag.toStored().toJson()), jsonEncode(scan.toJson()));
    });

    test('mehrere Ordner ueberstehen das Speichern', () async {
      await CollectionStore.save(CollectionState(
        folders: const [ScanFolder(id: 'default', name: 'Meine Sammlung'), ScanFolder(id: 't', name: 'Tausch')],
        activeFolderId: 'default',
        scans: [e(nami, ['default', 't']).toStored(), e(zoro, ['t']).toStored()],
      ));
      final geladen = (await CollectionStore.load()).scans;
      expect(geladen.map((s) => s.ordner), [['default', 't'], ['t']]);
    });

    test('doppelte, eigene und kaputte Angaben fallen beim Lesen heraus', () {
      StoredScan lies(Object? auch) => StoredScan.fromJson({'id': 'X', 'folder': 'a', 'how': 'number', 'at': 1, 'auch': auch})!;
      expect(lies(['b', 'a', 'b', 3]).ordner, ['a', 'b']);
      expect(lies('b').ordner, ['a']);
      expect(lies(null).ordner, ['a']);
    });
  });

  group('Zurueckholen', () {
    const standard = ScanFolder(id: 'default', name: 'Meine Sammlung');
    GeloeschteKarte weg(List<String> ordner, String name) =>
        GeloeschteKarte(scan: e(nami, ordner).toStored(), ordnerName: name, geloeschtAm: DateTime(2026, 12, 26));

    test('in alle Ordner, die es noch gibt', () {
      const tausch = ScanFolder(id: 't', name: 'Tausch');
      final beide = wiederherstellungsPlan([weg(['default', 't'], 'Meine Sammlung')], const [standard, tausch],
          ausweichOrdner: 'default');
      expect(beide.scans.single.ordner, ['default', 't']);
      final einer = wiederherstellungsPlan([weg(['x', 't'], 'Alt')], const [standard, tausch], ausweichOrdner: 'default');
      expect(einer.scans.single.ordner, ['t']);
      expect(einer.ordner, hasLength(2), reason: 'der geloeschte wird dafuer nicht neu angelegt');
    });

    test('gibt es keinen mehr, entsteht der eigentliche neu', () {
      final plan = wiederherstellungsPlan([weg(['x', 'y'], 'Alt')], const [standard], ausweichOrdner: 'default');
      expect(plan.scans.single.ordner, ['x']);
      expect(plan.ordner.last.name, 'Alt');
    });
  });

  group('Export und Import', () {
    String tabelle(List<CollectionEntry> l) =>
        CollectionExport.buildCsv(entries: l, folderName: (id) => 'Ordner $id', priceOf: (_) => 2);

    test('die ganze Sammlung nennt jede Karte einmal, mit ihren weiteren Ordnern', () {
      final zeilen = const LineSplitter().convert(tabelle([e(nami, ['a', 'b', 'c']), e(nami, ['a'])]).trim());
      expect(zeilen, hasLength(3), reason: 'Kopf, die kopierte und die einfache');
      expect(zeilen[1], contains(';1;2,00;2,00;Ordner a;'));
      expect(zeilen.where((z) => z.contains('Ordner b, Ordner c')), hasLength(1));
    });

    test('unsere Tabelle bleibt lesbar', () {
      final r = CollectionImport.read(tabelle([e(nami, ['a', 'b']), e(nami, ['a'])]), matcher: CardMatcher([nami]));
      expect(r.format, ImportFormat.eigeneCsv);
      expect(r.treffer.map((z) => (z.ordnerId, z.anzahl)), [('a', 1), ('a', 1)]);
    });

    ({OpCard card, String folder, int anzahl, Angaben angaben}) zeile(OpCard k, String ordner,
            {int anzahl = 1, Angaben angaben = Angaben.leer}) =>
        (card: k, folder: ordner, anzahl: anzahl, angaben: angaben);

    test('Ersetzen leert nur die genannten Ordner', () {
      final r = ordnerErsetzen(
          [e(nami, ['a']), e(nami, ['a', 'b']), e(zoro, ['b'])], {'a'}, [zeile(zoro, 'a', anzahl: 2)]);
      expect(wo(r.bestand), [['b'], ['b']]);
      expect(r.mengen, [2]);
    });

    test('Ersetzen: nennt die Datei eine kopierte Karte, ist es dieselbe und zaehlt nicht doppelt', () {
      const nm = Angaben(zustand: Zustand.nm);
      final sammlung = [e(nami, ['a', 'b'], angaben: nm), e(nami, ['a', 'b']), e(zoro, ['a'])];
      final r = ordnerErsetzen(sammlung, {'a'}, [
        zeile(nami, 'a', anzahl: 2),
        zeile(nami, 'a', angaben: nm),
        zeile(zoro, 'a'),
      ]);
      expect(wo(r.bestand), [['a', 'b'], ['a', 'b']]);
      expect(r.bestand.map((x) => x.angaben), [nm, Angaben.leer]);
      expect(r.mengen, [1, 0, 1], reason: 'eine Nami und Zoro kommen neu dazu');
    });

    test('Ersetzen: andere Angaben in der Datei gelten', () {
      const ja = Angaben(sprache: Sprache.ja);
      final r = ordnerErsetzen([e(nami, ['a', 'b'])], {'a'}, [zeile(nami, 'a', angaben: ja)]);
      expect(r.bestand.single.angaben, ja);
      expect(r.mengen, [0]);
    });
  });
}
