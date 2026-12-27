import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/collection_export.dart';
import 'package:onepiece_scanner/collection_import.dart';
import 'package:onepiece_scanner/collection_store.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_import.dart';
import 'package:onepiece_scanner/spiel_matcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'hilfe/spiel_muster.dart';

/// Import, Export und Speicher der anderen Spiele - vor allem: Nichts landet in der Sammlung
/// eines fremden Spiels.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ImportResult lies(String spiel, String text) {
    final k = musterKatalog(spiel);
    return SpielImport.read(text, katalog: k, matcher: SpielMatcher(k));
  }

  List<(String?, int)> karten(ImportResult r) => [for (final z in r.zeilen) (z.card?.id, z.anzahl)];

  group('Import', () {
    test('Tabelle mit Set, Nummer und Foil', () {
      final r = lies('mtg', 'Quantity,Name,Set Code,Collector Number,Foil\n'
          '2,"Boseiju, Who Endures",NEO,266,foil\n1,Sol Ring,CMM,396,\n1,Sol Ring,,,\n1,Unbekannt,XXX,1,');
      expect(r.format, ImportFormat.allgemeineCsv);
      expect(karten(r), [('NEO-266-FOIL', 2), ('CMM-396', 1), ('CMM-396', 1), (null, 1)]);
      expect(r.zeilen[2].hinweis, contains('neueste Ausgabe'));
      expect(r.warnungen.join(' '), contains('keine Ausgabe'));
    });

    test('Sprache und Zustand aus Dateien anderer Apps', () {
      final r = lies('mtg', 'Name,Set code,Collector number,Foil,Quantity,Condition,Language\n'
          'Sol Ring,CMM,396,normal,1,near_mint,de\n'
          'Sol Ring,CMM,396,normal,2,Lightly Played,Japanese\n'
          'Sol Ring,CMM,396,normal,1,,\n'
          'Sol Ring,CMM,396,normal,1,BGS 9,en');
      expect(r.zeilen.map((z) => z.angaben), const [
        Angaben(sprache: Sprache.de, zustand: Zustand.nm),
        Angaben(sprache: Sprache.ja, zustand: Zustand.ex),
        Angaben.leer,
        Angaben(sprache: Sprache.en),
      ]);
      expect(r.warnungen.where((w) => w.contains('nicht kennt')), hasLength(1));
      expect(lies('mtg', 'idProduct;idLanguage;Condition;Amount\n600001;3;EX;3').zeilen.single.angaben,
          const Angaben(sprache: Sprache.de, zustand: Zustand.ex));
    });

    test('Cardmarkets Bestandsexport ueber die Produktnummer', () {
      final r = lies('mtg', 'idProduct;Amount;isFoil\n600001;3;\n600001;1;1\n600004;1;1');
      expect(r.format, ImportFormat.cardmarketCsv);
      expect(karten(r), [('NEO-266', 3), ('NEO-266-FOIL', 1), ('NEO-412', 1)]);
    });

    test('Textliste mit Ueberschriften', () {
      final r = lies('mtg', 'Deck\n4 Lightning Bolt\n1x Sol Ring (LEA) 270\nZauberding');
      expect(karten(r), [('LEA-161', 4), ('LEA-270', 1), (null, 1)]);
      expect(karten(lies('pkm', '2 Pikachu SVI 63\n1 Glurak')), [('SV01-063', 2), ('SWSH4-025', 1)]);
      expect(karten(lies('fw', '4xFB01-010\n1 FB01-001-ALT')), [('FB01-010', 4), ('FB01-001-ALT', 1)]);
      expect(karten(lies('lor', '4 Elsa - Snow Queen\n1 Be Prepared')).map((e) => e.$1), ['S1-42', 'S1-128']);
      expect(
        karten(lies('ff', '3 Cloud (1-182L)\n1-182L Cloud\n2x Auron (30-001) Full Art\nRe-137C/16-099C\n2 Tifa')),
        [('1-182', 3), ('1-182', 1), ('30-001-ALT', 2), ('RE-137', 1), ('RE-137', 2)],
      );
      expect(lies('ff', '3 Cloud').zeilen.single.card, isNull, reason: 'zwei verschiedene Karten heissen so');
    });
  });

  CollectionEntry eintrag(String spiel, String id) =>
      CollectionEntry(card: musterKatalog(spiel).karte(id)!, folderId: 'default', how: 'manual', at: DateTime(2026, 12, 26));

  test('Cardmarket-Export von Magic laesst sich wieder einlesen', () {
    final csv = CollectionExport.buildCardmarketCsv(
      entries: [eintrag('mtg', 'NEO-266-FOIL'), eintrag('mtg', 'NEO-266-FOIL'), eintrag('mtg', 'CMM-396')],
      spiel: Spiel.magic,
      priceOf: (k) => musterPreise['mtg']![k.id] ?? 0,
      versionVon: (_) => null,
    );
    final r = lies('mtg', csv);
    expect(karten(r)..sort((a, b) => a.$1!.compareTo(b.$1!)), [('CMM-396', 1), ('NEO-266-FOIL', 2)]);
  });

  group('Speicher', () {
    CollectionState stand(String id) => CollectionState(
          folders: const [ScanFolder(id: 'default', name: 'Meine Sammlung')],
          activeFolderId: 'default',
          scans: [StoredScan(cardId: id, folderId: 'default', how: 'number', at: DateTime(2026, 12, 26))],
        );

    test('jedes Spiel fuer sich, One Piece unter dem alten Schluessel', () async {
      SharedPreferences.setMockInitialValues({'collection_v2': CollectionStore.encode(stand('OP01-016'))});
      await CollectionStore.save(stand('CMM-396'), spiel: Spiel.magic);
      await CollectionStore.save(stand('SV01-063'), spiel: Spiel.pokemon);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'collection_v2', 'collection_v2_mtg', 'collection_v2_pkm'});
      expect((await CollectionStore.load()).scans.single.cardId, 'OP01-016');
      expect((await CollectionStore.load(spiel: Spiel.magic)).scans.single.cardId, 'CMM-396');
      expect((await CollectionStore.load(spiel: Spiel.lorcana)).scans, isEmpty);
      expect(await CollectionStore.kartenJeSpiel(), {'op': 1, 'mtg': 1, 'pkm': 1});
    });

    test('die Sicherung eines Spiels passt nur zu diesem Spiel', () async {
      SharedPreferences.setMockInitialValues({});
      final magic = CollectionStore.encode(stand('CMM-396'), spiel: Spiel.magic);
      final onePiece = CollectionStore.encode(stand('OP01-016'));
      expect(jsonDecode(onePiece), isNot(contains('spiel')), reason: 'bis v0.17 lesbar geblieben');
      expect(await CollectionStore.importRaw(magic), isFalse);
      expect(await CollectionStore.importRaw(onePiece, spiel: Spiel.magic), isFalse);
      expect(await CollectionStore.importRaw(magic, spiel: Spiel.magic), isTrue);
      expect(await CollectionStore.importRaw(onePiece), isTrue);
    });

    test('Import zuruecknehmen trifft nur das eigene Spiel', () async {
      SharedPreferences.setMockInitialValues({
        'collection_v2': CollectionStore.encode(stand('OP01-016')),
        'collection_v2_mtg': CollectionStore.encode(stand('CMM-396'), spiel: Spiel.magic),
      });
      await CollectionStore.backupNow(spiel: Spiel.magic);
      await CollectionStore.save(stand('NEO-266'), spiel: Spiel.magic);
      expect(await CollectionStore.restoreBackup(), isFalse);
      expect(await CollectionStore.restoreBackup(spiel: Spiel.magic), isTrue);
      expect((await CollectionStore.load(spiel: Spiel.magic)).scans.single.cardId, 'CMM-396');
      expect((await CollectionStore.load()).scans.single.cardId, 'OP01-016');
    });
  });
}
