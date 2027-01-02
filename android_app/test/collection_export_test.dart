import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/collection_export.dart';
import 'package:onepiece_scanner/collection_import.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_import.dart';
import 'package:onepiece_scanner/spiel_matcher.dart';

import 'hilfe/spiel_muster.dart';

/// Der Export ist das Sicherungsnetz der Sammlung. Wenn er unvollstaendig ist,
/// faellt das erst auf, wenn man ihn braucht - also im schlimmsten Moment.
///
/// Der wichtigste Test hier ist der letzte: dieselbe Karte in zwei Ordnern muss
/// zwei Zeilen ergeben. Frueher wurde nur nach Karten-ID gruppiert, wodurch der
/// zweite Ordner samt seiner Karten aus der Sicherung verschwand.
void main() {
  OpCard karte(String id, {String name = 'Testkarte', bool alt = false, String selten = 'R'}) => OpCard(
        id: id,
        baseId: alt ? id.replaceAll('-ALT', '') : id,
        alt: alt,
        name: name,
        rarity: selten,
        cardType: 'Character',
        colors: const ['Red'],
        effect: '',
      );

  CollectionEntry eintrag(OpCard c, {String folder = 'default', String how = 'number', int at = 1000}) =>
      CollectionEntry(
        card: c,
        folderId: folder,
        how: how,
        at: DateTime.fromMillisecondsSinceEpoch(at),
      );

  String csv(List<CollectionEntry> entries,
          {int? Function(OpCard)? choiceOf,
          Spiel spiel = Spiel.onePiece,
          ExportOrdnung ordnung = ExportOrdnung.seltenheit}) =>
      CollectionExport.buildCsv(
        entries: entries,
        priceOf: (_) => 1.5,
        folderName: (id) => id == 'default' ? 'Meine Sammlung' : 'Doppelte',
        choiceOf: choiceOf,
        spiel: spiel,
        ordnung: ordnung,
      );

  List<String> zeilen(String inhalt) =>
      inhalt.trim().split('\n').map((z) => z.trimRight()).toList();

  /// Die Werte einer Spalte, ueber die Ueberschrift gefunden - ohne die Kopfzeile.
  List<String> spalte(List<String> z, String name) {
    final i = z.first.split(';').indexOf(name);
    expect(i, isNonNegative, reason: 'Spalte $name fehlt');
    return [for (final zeile in z.skip(1)) zeile.split(';')[i]];
  }

  group('CSV-Aufbau', () {
    test('Kopfzeile steht und enthaelt die technischen Spalten', () {
      final z = zeilen(csv([eintrag(karte('OP01-001'))]));
      expect(z.first.startsWith('Kartennummer;Name;Set;'), isTrue);
      expect(z.first.endsWith(';Alt-Art;Ordner-ID;Preiswahl'), isTrue);
    });

    test('Dubletten werden zu einer Zeile mit Anzahl zusammengefasst', () {
      final c = karte('OP01-001');
      final z = zeilen(csv([eintrag(c), eintrag(c), eintrag(c)]));
      expect(z.length, 2, reason: 'Kopfzeile plus eine Kartenzeile');
      expect(spalte(z, 'Anzahl'), ['3']);
      expect(spalte(z, 'Einzelpreis'), ['1,50']);
      expect(spalte(z, 'Gesamtpreis'), ['4,50']);
    });

    test('dieselbe Karte in zwei Ordnern ergibt ZWEI Zeilen', () {
      final c = karte('OP01-001');
      final z = zeilen(csv([
        eintrag(c),
        eintrag(c),
        eintrag(c, folder: 'f2'),
      ]));

      expect(z.length, 3, reason: 'Kopfzeile plus je eine Zeile pro Ordner');
      expect(spalte(z, 'Ordner'), containsAll(['Meine Sammlung', 'Doppelte']));
      expect(spalte(z, 'Anzahl')..sort(), ['1', '2']);
    });

    test('Ordner-ID wird mitgeschrieben, nicht nur der Name', () {
      final z = zeilen(csv([eintrag(karte('OP01-001'), folder: 'f2')]));
      expect(spalte(z, 'Ordner-ID'), ['f2']);
    });

    test('Alt-Art wird ausgewiesen', () {
      final z = zeilen(csv([
        eintrag(karte('OP01-001')),
        eintrag(karte('OP01-001-ALT', alt: true)),
      ]));
      expect(spalte(z, 'Kartennummer'), ['OP01-001', 'OP01-001-ALT']);
      expect(spalte(z, 'Alt-Art'), ['nein', 'ja']);
    });

    test('die gewaehlte Preisversion wird mitgeschrieben', () {
      final z = zeilen(csv([eintrag(karte('OP01-001'))], choiceOf: (_) => 4));
      expect(spalte(z, 'Preiswahl'), ['4']);
    });

    test('ohne gewaehlte Version bleibt die Spalte leer', () {
      final z = zeilen(csv([eintrag(karte('OP01-001'))]));
      expect(spalte(z, 'Preiswahl'), ['']);
    });

    test('Semikolon und Anfuehrungszeichen im Namen werden gequotet', () {
      final z = zeilen(csv([eintrag(karte('OP01-001', name: 'Zoro; der "Beste"'))]));
      expect(z[1].contains('"Zoro; der ""Beste"""'), isTrue);
    });

    test('Erkennungsart wird in Klartext uebersetzt', () {
      final z = zeilen(csv([
        eintrag(karte('OP01-001'), how: 'number+name'),
        eintrag(karte('OP02-002'), how: 'import'),
        eintrag(karte('OP03-003'), how: 'number'),
      ]));
      expect(spalte(z, 'Kartennummer'), ['OP01-001', 'OP02-002', 'OP03-003']);
      expect(spalte(z, 'Erkannt über'), ['Nummer + Name', 'Importiert', 'Nummer']);
    });

    test('leere Sammlung ergibt nur die Kopfzeile', () {
      expect(zeilen(csv([])).length, 1);
    });

    test('der Preisstand hat eine eigene Spalte, davor steht nichts - sonst geht der Filter nicht', () {
      String mitStand(String? stand) => CollectionExport.buildCsv(
            entries: [eintrag(karte('OP01-001'))],
            priceOf: (_) => 1,
            folderName: (_) => 'Meine Sammlung',
            priceAsOf: stand,
          );
      expect(zeilen(mitStand('2026-11-12')).first, startsWith('Kartennummer;'));
      expect(spalte(zeilen(mitStand('2026-11-12')), 'Preisstand'), ['12.11.2026']);
      expect(spalte(zeilen(mitStand('unbekannt')), 'Preisstand'), ['unbekannt']);
      expect(spalte(zeilen(mitStand(null)), 'Preisstand'), ['']);
    });
  });

  group('Reihenfolge', () {
    final bunt = [
      eintrag(karte('OP01-003', selten: 'C')),
      eintrag(karte('OP02-010', selten: 'SEC')),
      eintrag(karte('ST01-001', selten: 'SEC')),
      eintrag(karte('OP01-120', selten: 'SEC')),
      eintrag(karte('OP01-002', selten: 'TR')),
      eintrag(karte('OP01-001', selten: 'L')),
      eintrag(karte('P-001', selten: 'P')),
      eintrag(karte('OP01-004', selten: 'SP CARD')),
    ];

    test('nach Seltenheit: seltenste zuerst, darin nach Set und Nummer, ausgeschrieben', () {
      final z = zeilen(csv(bunt));
      expect(spalte(z, 'Kartennummer'),
          ['OP01-002', 'OP01-004', 'OP01-120', 'OP02-010', 'ST01-001', 'OP01-001', 'OP01-003', 'P-001']);
      expect(spalte(z, 'Seltenheit'), [
        'Treasure Rare', 'Special Card', 'Secret Rare', 'Secret Rare', 'Secret Rare', 'Leader', 'Common', 'Promo', //
      ]);
    });

    test('nach Set: wie frueher', () {
      expect(spalte(zeilen(csv(bunt, ordnung: ExportOrdnung.set)), 'Kartennummer'),
          ['OP01-001', 'OP01-002', 'OP01-003', 'OP01-004', 'OP01-120', 'OP02-010', 'ST01-001', 'P-001']);
    });

    test('auch in der Cardmarket-Datei und der Wunschliste', () {
      List<String> cardmarket(ExportOrdnung o) => zeilen(CollectionExport.buildCardmarketCsv(
              entries: bunt, priceOf: (_) => 1, versionVon: (_) => null, ordnung: o))
          .skip(1)
          .map((z) => z.split(',')[4])
          .toList();
      expect(cardmarket(ExportOrdnung.seltenheit).take(3), ['OP01-002', 'OP01-004', 'OP01-120']);
      expect(cardmarket(ExportOrdnung.set).take(3), ['OP01-001', 'OP01-002', 'OP01-003']);
      expect(CollectionExport.buildWunschliste(bunt).split('\n').first, endsWith('OP01-002'));
      expect(CollectionExport.buildWunschliste(bunt, ordnung: ExportOrdnung.set).split('\n').first, endsWith('OP01-001'));
    });

    // Je Spiel: Karten in falscher Reihenfolge hinein, die seltenste muss oben stehen
    for (final (id, karten, seltenheiten) in [
      ('mtg', ['LEA-295', 'CMM-396', 'NEO-266', 'CMM-236'], ['Mythic Rare', 'Rare', 'Uncommon', 'Common']),
      ('pkm', ['SV01-063', 'SV01-191', 'BASE1-4', 'SV01-199'], ['ACE SPEC Rare', 'Rare', 'Uncommon', 'Common']),
      ('lor', ['S1-42', 'S1-128', 'S2-42', 'S1-207'], ['Enchanted', 'Legendary', 'Rare', 'Uncommon']),
      ('fw', ['FB01-020', 'FB01-010', 'FB01-001'], null),
      ('ff', ['RE-137', '30-010', '1-182'], null),
    ]) {
      test('$id: seltenste zuerst, und die Datei laesst sich wieder einlesen', () {
        final katalog = musterKatalog(id), spiel = Spiel.finde(id)!;
        final text = csv([for (final k in karten) eintrag(katalog.karte(k)!)], spiel: spiel);
        final z = zeilen(text);
        final raenge = [for (final k in spalte(z, 'Kartennummer')) spiel.seltenheitsRang(katalog.karte(k)!.rarity)];
        expect(raenge, [...raenge]..sort());
        expect(raenge.toSet(), hasLength(greaterThan(1)), reason: 'sonst prueft der Test nichts');
        if (seltenheiten != null) expect(spalte(z, 'Seltenheit'), seltenheiten);

        final r = SpielImport.read(text, katalog: katalog, matcher: SpielMatcher(katalog));
        expect(r.format, ImportFormat.eigeneCsv);
        expect(r.fehler, isEmpty);
        expect({for (final t in r.treffer) t.card!.id}, karten.toSet());
      });
    }
  });

  group('Sicherungsdatei', () {
    test('der gespeicherte Zustand wird unveraendert eingebettet', () {
      final roh = jsonEncode({
        'v': 2,
        'scans': [
          {'id': 'OP01-001', 'folder': 'default', 'how': 'number', 'at': 1700}
        ],
        'priceChoice': {'OP01-001': 2},
      });

      final sicherung = jsonDecode(
        CollectionExport.buildBackupJson(roh, at: DateTime.utc(2026, 11, 13)),
      ) as Map<String, dynamic>;

      expect(sicherung['kind'], 'collection-backup');
      expect(sicherung['app'], 'onepiece-scanner');
      expect(sicherung['exportedAt'], '2026-11-13T00:00:00.000Z');
      expect(jsonEncode(sicherung['state']), jsonEncode(jsonDecode(roh)));
    });

    test('auch ein unlesbarer Stand wird mitgenommen statt verworfen', () {
      final sicherung = jsonDecode(CollectionExport.buildBackupJson('{kaputt'))
          as Map<String, dynamic>;
      expect(sicherung['state'], '{kaputt');
    });
  });
}
