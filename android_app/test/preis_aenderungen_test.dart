import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/preis_aenderungen.dart';
import 'package:onepiece_scanner/price_history.dart';

/// Preisaenderungen der Sammlung: Vergleich ueber 1, 7 oder 30 Tage - nie ueber den
/// 24.11.2026 hinaus, davor waren einige Preise falsch zugeordnet.
void main() {
  OpCard karte(String id, String name) =>
      OpCard(id: id, baseId: id, alt: false, name: name, rarity: 'C', cardType: 'CHARACTER', effect: '');

  final bulk = karte('OP01-001', 'Zoro');
  final faellt = karte('OP01-002', 'Nami');
  final gleich = karte('OP01-003', 'Usopp');
  final neu = karte('OP01-004', 'Sanji');
  final heuteOhne = karte('OP01-005', 'Chopper');
  final altesSet = karte('OP02-001', 'Ace');

  final historien = {
    'OP01': const SetHistory(
      dates: ['2026-11-20', '2026-11-23', '2026-11-24', '2026-12-12', '2026-12-18', '2026-12-19'],
      prices: {
        // Vor dem 24.11. ein falscher Preis - darf nie Vergleichswert sein
        'OP01-001': [999, 999, 100, 120, 150, 300],
        'OP01-002': [null, null, 500, 480, null, 400],
        'OP01-003': [100, 100, 100, 100, 100, 100],
        'OP01-004': [null, null, null, null, null, 250],
        'OP01-005': [50, 50, 50, 50, 70, null],
      },
    ),
    // Verlauf dieses Sets ist nicht bis heute aktualisiert
    'OP02': const SetHistory(dates: ['2026-11-24', '2026-12-18'], prices: {'OP02-001': [100, 200]}),
  };

  final bestand = {bulk: 2, faellt: 1, gleich: 1, neu: 1, heuteOhne: 1, altesSet: 1};

  AenderungsBericht rechnen(int tage) => PreisAenderungen.berechnen(bestand: bestand, historien: historien, tage: tage);

  Map<String, PreisAenderung> jeId(AenderungsBericht b) => {for (final a in b.aenderungen) a.karte.id: a};

  test('7 Tage: Vergleich mit dem Stand vor einer Woche', () {
    final b = rechnen(7);
    expect(b.bis, '2026-12-19');
    expect(b.seit, '2026-12-12');
    expect(b.gekappt, isFalse);
    final a = jeId(b);
    expect(a.keys, unorderedEquals(['OP01-001', 'OP01-002', 'OP01-003']));
    expect(a['OP01-001']!.vorher, 1.20);
    expect(a['OP01-001']!.jetzt, 3.00);
    expect(a['OP01-001']!.differenz, closeTo(1.80, 1e-9));
    expect(a['OP01-001']!.differenzGesamt, closeTo(3.60, 1e-9));
    expect(a['OP01-001']!.prozent, closeTo(150, 1e-9));
    expect(a['OP01-002']!.differenz, closeTo(-0.80, 1e-9));
    expect(a['OP01-003']!.gleich, isTrue);
    expect(b.ohneVergleich, 3, reason: 'neu erschienen, heute ohne Preis, Set-Verlauf veraltet');
    expect(b.summe, closeTo(2.80, 1e-9));
    expect(b.gestiegen, 1);
    expect(b.gefallen, 1);
  });

  test('30 Tage werden am 24.11. gekappt - der falsche Preis davor zaehlt nie', () {
    final b = rechnen(30);
    expect(b.gekappt, isTrue);
    expect(b.seit, kPreiseVerlaesslichAb);
    final a = jeId(b);
    expect(a['OP01-001']!.vorher, 1.00);
    expect(a['OP01-001']!.seit, '2026-11-24');
  });

  test('1 Tag: fehlt gestern ein Preis, gilt der letzte davor', () {
    final a = jeId(rechnen(1));
    expect(a['OP01-001']!.vorher, 1.50);
    expect(a['OP01-002']!.vorher, 4.80);
    expect(a['OP01-002']!.seit, '2026-12-12');
  });

  test('ohne Sammlung oder Verlauf: leerer Bericht', () {
    expect(PreisAenderungen.berechnen(bestand: const {}, historien: historien, tage: 7).aenderungen, isEmpty);
    expect(PreisAenderungen.berechnen(bestand: bestand, historien: const {}, tage: 7).bis, isNull);
  });

  group('Filter', () {
    final liste = rechnen(7).aenderungen;
    List<String> ids(AenderungsFilter f, [AenderungsSortierung s = AenderungsSortierung.betrag]) =>
        PreisAenderungen.auswaehlen(liste, f, s).map((a) => a.karte.id).toList();

    test('Richtung, unveraenderte Karten nur auf Wunsch', () {
      expect(ids(const AenderungsFilter()), ['OP01-001', 'OP01-002']);
      expect(ids(const AenderungsFilter(richtung: Richtung.gestiegen)), ['OP01-001']);
      expect(ids(const AenderungsFilter(richtung: Richtung.gefallen)), ['OP01-002']);
      expect(ids(const AenderungsFilter(unveraenderte: true)), ['OP01-001', 'OP01-002', 'OP01-003']);
    });

    test('auffaellig: ab einem Betrag, in beide Richtungen', () {
      expect(ids(const AenderungsFilter(mindestens: 1.00)), ['OP01-001']);
      expect(ids(const AenderungsFilter(mindestens: 0.80)), ['OP01-001', 'OP01-002']);
      expect(const AenderungsFilter(mindestens: 1).mit(mindestensLoeschen: true).mindestens, isNull);
    });

    test('Spannen wie eingetippt - mit Vorzeichen fuer die Aenderung', () {
      expect(ids(const AenderungsFilter(aenderungVon: -1, aenderungBis: -0.5)), ['OP01-002']);
      expect(ids(const AenderungsFilter(aenderungVon: 1.80)), ['OP01-001'], reason: 'Grenze eingeschlossen');
      expect(ids(const AenderungsFilter(preisVon: 3.00, preisBis: 3.50)), ['OP01-001']);
      expect(ids(const AenderungsFilter(preisBis: 2.00, unveraenderte: true)), ['OP01-003']);
      const f = AenderungsFilter(aenderungVon: 1, preisBis: 5, richtung: Richtung.gestiegen);
      expect(f.spanneGesetzt, isTrue);
      final ohne = f.mit(spannenLoeschen: true);
      expect(ohne.spanneGesetzt, isFalse);
      expect(ohne.richtung, Richtung.gestiegen);
    });

    test('Sortierung: bei "Alle" zaehlt der Betrag, starke Verluste stehen oben mit', () {
      final verlust = PreisAenderung(karte: karte('OP01-009', 'Robin'), anzahl: 1, vorher: 9.5, jetzt: 4.5, seit: '2026-12-12');
      final mit = [...liste, verlust];
      List<String> sortiert(AenderungsSortierung s, [Richtung r = Richtung.alle]) =>
          PreisAenderungen.auswaehlen(mit, AenderungsFilter(richtung: r), s).map((a) => a.karte.id).toList();
      expect(sortiert(AenderungsSortierung.betrag), ['OP01-009', 'OP01-001', 'OP01-002']);
      expect(sortiert(AenderungsSortierung.betrag, Richtung.gefallen), ['OP01-009', 'OP01-002']);
      expect(sortiert(AenderungsSortierung.prozent), ['OP01-001', 'OP01-009', 'OP01-002']);
      expect(sortiert(AenderungsSortierung.gesamt), ['OP01-009', 'OP01-001', 'OP01-002']);
      expect(sortiert(AenderungsSortierung.preis), ['OP01-009', 'OP01-002', 'OP01-001']);
      expect(sortiert(AenderungsSortierung.name), ['OP01-002', 'OP01-009', 'OP01-001']);
    });
  });
}
