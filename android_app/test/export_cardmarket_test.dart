import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/card_versions.dart';
import 'package:onepiece_scanner/collection_export.dart';
import 'package:onepiece_scanner/collection_import.dart';
import 'package:onepiece_scanner/collection_view.dart';
import 'package:onepiece_scanner/export_blatt.dart';

/// Export fuer Cardmarket: eine Zeile je Produktnummer, die gewaehlte Version zaehlt, und
/// was die App selbst exportiert, liest sie unveraendert wieder ein.
void main() {
  OpCard karte(String id, {String name = 'Edward.Newgate', int? idProduct, double? preis, bool jpOnly = false}) {
    final baseId = id.replaceAll(RegExp(r'-ALT\d*$'), '');
    return OpCard(
      id: id,
      baseId: baseId,
      alt: id != baseId,
      name: name,
      rarity: 'R',
      cardType: 'CHARACTER',
      effect: '',
      jpOnly: jpOnly,
      price: preis == null
          ? null
          : CardPrice(
              amount: preis,
              currency: 'EUR',
              basis: 'trend',
              source: 'cardmarket',
              asOf: '2026-12-19',
              idProduct: idProduct,
            ),
    );
  }

  CollectionEntry eintrag(OpCard k, {String ordner = 'default', Angaben angaben = Angaben.leer}) =>
      CollectionEntry(card: k, folderId: ordner, how: 'number', at: DateTime(2026, 12, 19), angaben: angaben);

  final versionen = VersionsDaten.parse('''
{"asOf":"2026-12-19",
 "ausgaben":{"6492":"The World's Strongest Warriors","6723":"The World's Strongest Warriors (Asia Region Legal)",
             "6772":"The Dominance of God","7001":"Japanese Promos (Non-English)"},
 "versionen":{"OP17-040":[[904855,6723,6],[904022,6492,16,[0]],[904023,6492,2550,[1]],[923820,6772,7446]],
              "OP01-016":[[700001,7001,500]]}}
''')!;

  final normal = karte('OP17-040', idProduct: 904022, preis: 0.16);
  final parallele = karte('OP17-040-ALT', idProduct: 904023, preis: 25.50);
  final nami = karte('OP01-016', name: 'Nami', idProduct: 300001, preis: 0.80);

  List<String> zeilen(String text) => const LineSplitter().convert(text.trim());

  String cardmarket(List<CollectionEntry> eintraege, {Map<String, int> wahl = const {}}) {
    KartenVersion? version(OpCard k) => versionen.geltend(k, wahl[k.id]);
    return CollectionExport.buildCardmarketCsv(
      entries: eintraege,
      priceOf: (k) => version(k)?.preis ?? k.price?.amount ?? 0,
      versionVon: version,
    );
  }

  group('Cardmarket-Datei', () {
    test('eine Zeile je Produktnummer, ueber Ordner hinweg zusammengezaehlt', () {
      final z = zeilen(cardmarket([
        eintrag(normal),
        eintrag(normal, ordner: 'tausch'),
        eintrag(parallele),
      ]));
      expect(z.first, 'cardmarketId,quantity,name,set,cn,condition,language,price,comment');
      expect(z, hasLength(3));
      expect(z[1], "904022,2,Edward.Newgate,The World's Strongest Warriors,OP17-040,NM,English,0.16,");
      expect(z[2], "904023,1,Edward.Newgate,The World's Strongest Warriors,OP17-040,NM,English,25.50,");
    });

    test('gewaehlte Version: deren Produktnummer, Ausgabe und Preis', () {
      final z = zeilen(cardmarket([eintrag(normal)], wahl: const {'OP17-040': 923820}));
      expect(z[1], '923820,1,Edward.Newgate,The Dominance of God,OP17-040,NM,English,74.46,');
    });

    test('ohne Version gilt die Produktnummer des Katalogs, ohne beides bleibt die Spalte leer', () {
      final ohne = karte('ST01-001', name: 'Monkey.D.Luffy, Gear 5');
      final z = zeilen(cardmarket([eintrag(nami), eintrag(ohne)]));
      expect(z[1], '300001,1,Nami,,OP01-016,NM,English,0.80,');
      // Komma im Namen wird gequotet, kein Preis bleibt leer
      expect(z[2], ',1,"Monkey.D.Luffy, Gear 5",,ST01-001,NM,English,,');
    });

    test('Sprache: Japanisch bei japanischen Drucken und Non-English-Ausgaben', () {
      expect(CollectionExport.cardmarketSprache(karte('OP01-016', jpOnly: true), null), 'Japanese');
      expect(CollectionExport.cardmarketSprache(nami, versionen.produkt('OP01-016', 700001)), 'Japanese');
      expect(CollectionExport.cardmarketSprache(normal, versionen.produkt('OP17-040', 904855)), 'English',
          reason: 'Asia Region Legal ist englisch');
      final nichtEnglisch = versionen.produkt('OP01-016', 700001);
      expect(CollectionExport.cardmarketSprache(nami, nichtEnglisch, Sprache.ko), 'Korean');
      expect(CollectionExport.cardmarketSprache(nami, nichtEnglisch, Sprache.en), 'Japanese',
          reason: 'eine Non-English-Ausgabe ist nicht englisch');
      expect(CollectionExport.cardmarketSprache(nami, null, Sprache.zhs), 'Simplified Chinese');
    });

    test('Sprache und Zustand je Exemplar: eigene Zeilen, ohne Angabe NM und Englisch', () {
      const deutsch = Angaben(sprache: Sprache.de, zustand: Zustand.ex);
      final text = cardmarket([
        eintrag(nami),
        eintrag(nami, angaben: deutsch),
        eintrag(nami, angaben: deutsch.mitTausch(true)),
        eintrag(nami, angaben: const Angaben(sprache: Sprache.en, zustand: Zustand.nm)),
      ]);
      expect(zeilen(text).skip(1), ['300001,2,Nami,,OP01-016,NM,English,0.80,', '300001,2,Nami,,OP01-016,EX,German,0.80,']);
      final r = CollectionImport.read(text, matcher: CardMatcher([nami]), versionen: versionen);
      expect(r.treffer.map((z) => (z.anzahl, z.angaben)),
          [(2, const Angaben(sprache: Sprache.en, zustand: Zustand.nm)), (2, deutsch)]);
    });

    test('unsere Tabelle: Angaben hin und zurueck, die Raender bleiben', () {
      const deutsch = Angaben(sprache: Sprache.de, zustand: Zustand.ex, tausch: true);
      final text = CollectionExport.buildCsv(
        entries: [eintrag(nami, angaben: deutsch), eintrag(nami), eintrag(nami)],
        folderName: (_) => 'Meine Sammlung',
        priceOf: (_) => 0.8,
      );
      final kopf = zeilen(text).first.replaceFirst('\uFEFF', '');
      expect(kopf, startsWith('Kartennummer;Name;Set;'));
      expect(kopf, contains(';Ordner;Sprache;Zustand;Zum Tauschen;Auch in;'));
      expect(kopf, endsWith(';Alt-Art;Ordner-ID;Preiswahl'));
      expect(text, contains(';Deutsch;EX;ja;'));
      final r = CollectionImport.read(text, matcher: CardMatcher([nami]));
      expect(r.format, ImportFormat.eigeneCsv);
      expect({for (final z in r.treffer) z.angaben: z.anzahl}, {deutsch: 1, Angaben.leer: 2});
      expect(r.warnungen, isEmpty);
    });

    test('Hilfsnamen der Datenaufbereitung werden nicht als Ausgabe ausgegeben', () {
      KartenVersion v(String ausgabe) => KartenVersion(idProduct: 1, idExpansion: 1, ausgabe: ausgabe, preis: 1);
      expect(CollectionExport.cardmarketAusgabe(null), '');
      expect(CollectionExport.cardmarketAusgabe(v('Sonderausgabe OP12')), '');
      expect(CollectionExport.cardmarketAusgabe(v('Promo-Sammlung')), '');
      expect(CollectionExport.cardmarketAusgabe(v('Cardmarket-Ausgabe 5262')), '');
      expect(CollectionExport.cardmarketAusgabe(v('Promos · Nr. 5262')), 'Promos');
      expect(CollectionExport.cardmarketAusgabe(v('The Dominance of God')), 'The Dominance of God');
    });

    test('was die App exportiert, liest sie wieder ein - samt gewaehlter Version', () {
      final text = cardmarket(
        [eintrag(normal), eintrag(parallele), eintrag(nami), eintrag(nami)],
        wahl: const {'OP17-040': 923820},
      );
      final r = CollectionImport.read(text, matcher: CardMatcher([normal, parallele, nami]), versionen: versionen);
      expect(r.format, ImportFormat.cardmarketCsv);
      expect(r.fehler, isEmpty);
      final jeKarte = {for (final z in r.treffer) z.card!.id: z};
      expect(jeKarte.keys, unorderedEquals(['OP17-040', 'OP17-040-ALT', 'OP01-016']));
      expect(jeKarte['OP17-040']!.preiswahl, 923820);
      expect(jeKarte['OP17-040-ALT']!.preiswahl, isNull, reason: 'die automatische Version der Parallele');
      expect(jeKarte['OP01-016']!.anzahl, 2);
    });

    test('ohne Versionsdaten findet der Import die Karte ueber die Nummer', () {
      final text = cardmarket([eintrag(normal)], wahl: const {'OP17-040': 923820});
      final r = CollectionImport.read(text, matcher: CardMatcher([normal, parallele]));
      expect(r.treffer.single.card!.id, 'OP17-040');
      expect(r.treffer.single.preiswahl, isNull);
    });
  });

  group('Wunschliste als Text', () {
    test('eine Zeile je Nummer, Motive zusammengezaehlt, Klammern entfernt', () {
      final galdino = karte('OP05-058', name: 'Mr.3(Galdino)');
      final text = CollectionExport.buildWunschliste([
        eintrag(normal),
        eintrag(parallele),
        eintrag(galdino),
        eintrag(nami),
        eintrag(nami),
      ]);
      expect(text.split('\n'), ['2x Nami OP01-016', '1x Mr.3 Galdino OP05-058', '2x Edward.Newgate OP17-040']);
    });
  });

  group('Dateien', () {
    test('Dateiname nennt Umfang, Format und Datum', () {
      final am = DateTime(2026, 12, 9);
      expect(CollectionExport.dateiname(ExportFormat.cardmarket, am: am), 'onepiece-sammlung-cardmarket-2026-12-09.csv');
      expect(CollectionExport.dateiname(ExportFormat.wunschliste, ordnerName: 'Tausch Ärger/Doppelte!', am: am),
          'onepiece-tausch-aerger-doppelte-wunschliste-2026-12-09.txt');
      expect(CollectionExport.dateiname(ExportFormat.tabelle, ordnerName: '!!!', am: am),
          'onepiece-ordner-tabelle-2026-12-09.csv');
    });

    ExportInhalt inhalt(ExportFormat f, {String? ordnerName, String? roh}) => exportInhalt(
          format: f,
          eintraege: [eintrag(normal), eintrag(nami)],
          preisVon: (k) => k.price?.amount ?? 0,
          wahlVon: (_) => null,
          versionVon: (k) => versionen.geltend(k, null),
          ordnerNameVon: (_) => 'Meine Sammlung',
          ordnerName: ordnerName,
          sicherungRoh: roh,
          am: DateTime(2026, 12, 19),
        );

    test('nur die Excel-Tabelle bekommt die UTF-8-Kennung', () {
      expect(inhalt(ExportFormat.tabelle).bytes.take(3), [0xEF, 0xBB, 0xBF]);
      expect(inhalt(ExportFormat.cardmarket).bytes.first, isNot(0xEF));
      expect(inhalt(ExportFormat.cardmarket).mime, 'text/csv');
      expect(inhalt(ExportFormat.wunschliste).mime, 'text/plain');
      expect(inhalt(ExportFormat.cardmarket).karten, 2);
    });

    test('die Sicherung umfasst immer alles und traegt keinen Ordnernamen', () {
      final s = inhalt(ExportFormat.sicherung, ordnerName: 'Tausch', roh: '{"scans":[]}');
      expect(s.name, 'onepiece-sammlung-sicherung-2026-12-19.json');
      final j = jsonDecode(s.text) as Map;
      expect(j['kind'], 'collection-backup');
      expect(j['state'], {'scans': []});
    });
  });
}
