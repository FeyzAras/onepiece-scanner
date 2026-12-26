import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/deck_model.dart';
import 'package:onepiece_scanner/meta_model.dart';
import 'package:onepiece_scanner/meta_ordnung.dart';

/// Ranglisten lesen, ordnen und eingrenzen - ohne Oberflaeche.
void main() {
  OpCard leader(String id, String name, List<String> farben) => OpCard(
      id: id, baseId: id, alt: false, name: name, rarity: 'L', cardType: 'LEADER', effect: '', colors: farben);

  final katalog = {
    'A-1': leader('A-1', 'Luffy', ['Red']),
    'B-1': leader('B-1', 'Buggy', ['Blue', 'Purple']),
    'C-1': leader('C-1', 'Zoro', ['Green']),
  };
  OpCard? karteVon(String id) => katalog[id];

  Deck deck(String name, String l, String karten, {String set = 'OP18', String f = 'en', int w = 1, String d = '12/1/2026', String? t, String? h, String? p}) =>
      Deck.fromJson({'n': name, 'l': l, 's': set, 'f': f, 'w': w, 'd': d, 't': t, 'h': h, 'p': p, 'c': karten})!;

  // Rangliste: Luffy, Buggy, Zoro, D-1 (ohne Rang)
  final rangliste = MetaRangliste.ausTopdecks({
    's': 'OP18', 'f': 'en', 't': 3, 'n': 9, 'von': '2026-11-16', 'bis': '2026-12-20',
    'r': [
      {'l': 'A-1', 'n': 3, 'p': 50, 'e': 1, 't': 3, 'st': 'S'},
      {'l': 'B-1', 'n': 9, 'p': 30, 'e': 4, 't': 2, 'st': 'A'},
      {'l': 'C-1', 'n': 2, 'p': 10, 'e': 1, 't': 1, 'st': 'B'},
      {'l': 'D-1', 'n': 1, 'p': 1},
    ],
  })!;
  final decks = [
    deck('Luffy A', 'A-1', '1xA-1 4xX-1 4xX-2', w: 10, t: 'Regional', h: 'Bandai', p: 'Ana'),
    deck('Luffy B', 'A-1', '1xA-1 4xX-3', w: 30, d: '12/5/2026', t: 'Treasure Cup', h: 'Bandai'),
    deck('Buggy', 'B-1', '1xB-1 4xX-4', w: 5, t: 'Regional', h: 'Bandai', p: 'Ben'),
    deck('Zoro alt', 'C-1', '1xC-1 1xX-5', set: 'OP16', d: '6/1/2026'),
    deck('Zoro neu', 'C-1', '1xC-1 3xX-5', set: 'OP17', d: '9/1/2026'),
    deck('Zoro jp', 'C-1', '1xC-1', f: 'jp'),
  ];
  // Buggy komplett, Zoro (neu) halb, Luffy fast nichts
  final besitz = {'B-1': 1, 'X-4': 7, 'C-1': 1, 'X-5': 1, 'A-1': 1};
  int hat(String id) => besitz[id] ?? 0;

  List<LeaderZeile> zeilen() =>
      leaderZeilen(rangliste, decks: decks, besitz: hat, karteVon: karteVon, namen: {'D-1': 'Neuer Leader'});
  List<String> namen(Iterable<LeaderZeile> l) => [for (final z in l) z.name];

  group('Leader', () {
    test('Rang aus der Quelle, Listen beste zuerst, fehlende aus dem neuesten anderen Set', () {
      final z = zeilen();
      expect(namen(z), ['Luffy', 'Buggy', 'Zoro', 'Neuer Leader']);
      expect(z.map((x) => x.rang), [1, 2, 3, null]);
      expect(z[0].decks.map((d) => d.name), ['Luffy B', 'Luffy A']);
      expect(z[0].decksAusSet, isNull);
      expect(z[0].beste!.owned, 1);
      expect(z[2].decks.map((d) => d.name), ['Zoro neu'], reason: 'nicht OP16 und nicht das japanische Format');
      expect(z[2].decksAusSet, 'OP17');
      expect(z[3].beste, isNull);
    });

    test('Rangliste: die Besten oben, auch ohne eine einzige Karte', () {
      expect(namen(leaderOrdnen(zeilen(), const MetaFilter(), MetaSortierung.rangliste)),
          ['Luffy', 'Buggy', 'Zoro', 'Neuer Leader']);
    });

    test('Vorhanden, dann Rangliste: erst die Besitzstufe, darin der Rang', () {
      expect(namen(leaderOrdnen(zeilen(), const MetaFilter(), MetaSortierung.vorhanden)),
          ['Buggy', 'Zoro', 'Luffy', 'Neuer Leader']);
      final alleGleich = leaderZeilen(rangliste, decks: decks, besitz: (_) => 9, karteVon: karteVon);
      expect(namen(leaderOrdnen(alleGleich, const MetaFilter(), MetaSortierung.vorhanden)),
          ['Luffy', 'Buggy', 'Zoro', 'D-1'], reason: 'alles komplett - dann zaehlt nur noch der Rang');
    });

    test('weitere Sortierungen, bei Gleichstand gilt der Rang', () {
      expect(namen(leaderOrdnen(zeilen(), const MetaFilter(), MetaSortierung.gespielt)).first, 'Buggy');
      expect(namen(leaderOrdnen(zeilen(), const MetaFilter(), MetaSortierung.turniersiege)),
          ['Buggy', 'Luffy', 'Zoro', 'Neuer Leader']);
      expect(namen(leaderOrdnen(zeilen(), const MetaFilter(), MetaSortierung.leader)),
          ['Buggy', 'Luffy', 'Neuer Leader', 'Zoro']);
    });

    test('Filter: Farbe, Leader, Besitz, Suche - der Rang bleibt der aus der ganzen Liste', () {
      List<LeaderZeile> mit(MetaFilter f) => leaderOrdnen(zeilen(), f, MetaSortierung.rangliste);
      expect(mit(const MetaFilter(farben: {'Purple', 'Green'})).map((z) => (z.name, z.rang)), [('Buggy', 2), ('Zoro', 3)]);
      expect(namen(mit(const MetaFilter(leader: 'C-1'))), ['Zoro']);
      expect(namen(mit(const MetaFilter(besitz: MetaBesitz.halb))), ['Buggy', 'Zoro']);
      expect(namen(mit(const MetaFilter(besitz: MetaBesitz.komplett))), ['Buggy']);
      expect(namen(mit(const MetaFilter(suche: 'lUF'))), ['Luffy']);
      expect(namen(mit(const MetaFilter(suche: 'd-1'))), ['Neuer Leader']);
    });

    test('Filter aendern und zaehlen', () {
      final f = const MetaFilter().mit(farben: {'Red'}, leader: 'A-1', besitz: MetaBesitz.halb, suche: 'x');
      expect(f.anzahl, 2);
      expect(f.mit(leaderLoeschen: true).leader, isNull);
      expect(f.mit(suche: '').leader, 'A-1');
      expect(const MetaFilter().leer, isTrue);
      expect(const MetaFilter(suche: 'x').leer, isFalse);
    });
  });

  test('Besitzstufen an den Grenzen', () {
    BesitzStufe s(int hat, int braucht) => BesitzStufe.fuer(DeckCoverage(hat, braucht));
    expect([s(50, 50), s(49, 50), s(40, 50), s(39, 50), s(25, 50), s(24, 50), s(13, 50), s(12, 50), s(0, 50)], [
      BesitzStufe.komplett, BesitzStufe.viel, BesitzStufe.viel, BesitzStufe.halb, BesitzStufe.halb,
      BesitzStufe.wenig, BesitzStufe.wenig, BesitzStufe.kaum, BesitzStufe.kaum,
    ]);
    expect(BesitzStufe.fuer(null), BesitzStufe.unbekannt);
  });

  group('Decks und Turniere', () {
    List<String> decksNach(MetaSortierung s, [MetaFilter f = const MetaFilter()]) => [
          for (final z in decksOrdnen(decks.where((d) => d.set == 'OP18' && d.format == 'en'), zeilen(), f, s,
              besitz: hat, karteVon: karteVon))
            z.deck.name,
        ];

    test('Decks nach Rang des Leaders, nach Besitz und nach Datum', () {
      expect(decksNach(MetaSortierung.rangliste), ['Luffy B', 'Luffy A', 'Buggy']);
      expect(decksNach(MetaSortierung.vorhanden), ['Buggy', 'Luffy B', 'Luffy A']);
      expect(decksNach(MetaSortierung.neueste), ['Luffy B', 'Luffy A', 'Buggy']);
      expect(decksNach(MetaSortierung.leader), ['Buggy', 'Luffy B', 'Luffy A']);
      expect(decksNach(MetaSortierung.rangliste, const MetaFilter(suche: 'ben')), ['Buggy'], reason: 'Spielername');
    });

    test('Turniere vor Ort: nach Datum, darin das beste Deck zuerst', () {
      final t = turniereAus(decks.where((d) => d.set == 'OP18' && d.format == 'en'));
      expect(t.map((x) => (x.name, x.tag, x.decks.length)), [('Treasure Cup', '2026-12-05', 1), ('Regional', '2026-12-01', 2)]);
      expect(t.last.decks.first.name, 'Luffy A');
      expect(turniereFiltern(t, const MetaFilter(leader: 'B-1'), karteVon).map((x) => x.name), ['Regional']);
      expect(turniereFiltern(t, const MetaFilter(suche: 'treas'), karteVon), hasLength(1));
    });

    test('Online-Turniere nach Leader und Farbe unter den ersten acht', () {
      final t = [
        MetaTurnier.fromJson({'id': 'x', 'n': 'Cup', 'd': '2026-12-01', 'z': 40, 't': [[1, 'B-1', 6, 0]]})!,
      ];
      expect(onlineTurniereFiltern(t, const MetaFilter(farben: {'Blue'}), karteVon), hasLength(1));
      expect(onlineTurniereFiltern(t, const MetaFilter(farben: {'Red'}), karteVon), isEmpty);
      expect(t.single.url, 'https://play.limitlesstcg.com/tournament/x/standings');
    });
  });

  test('Anzeige von Datum und Prozent', () {
    expect(tagAnzeige('2026-12-03'), '03.12.2026');
    expect(tagAnzeige('2026-12-03', kurz: true), '03.12.');
    expect(tagAnzeige('bald'), 'bald');
    expect(prozent(0.5561), '55,6 %');
    expect(prozent(0.5, stellen: 0), '50 %');
  });

  test('Browser-Links tragen das gewaehlte Set', () {
    expect(metaSeiten.map((s) => s.url('OP18')), [
      'https://deckbuilder.egmanevents.com/optcg/tournaments?format=OP18',
      'https://deckbuilder.egmanevents.com/optcg/meta',
      'https://oplaytcg.com/de/meta-stats',
      'https://stats.tcgmatchmaking.com/decklist',
    ]);
  });

  group('Limitless-Datei', () {
    test('der mitgelieferte Stand ist vollstaendig und in sich schluessig', () {
      final m = MetaDaten.parse(File('assets/meta.json').readAsStringSync())!;
      expect(m.stand, matches(r'^\d{4}-\d\d-\d\d$'));
      for (final s in m.sets) {
        expect(s.rang, isNotEmpty, reason: s.set);
        expect(s.turnierListe, hasLength(s.turniere), reason: s.set);
        for (final z in s.zeilen) {
          expect(z.stufe != null, z.partien >= m.minPartien, reason: '${s.set} ${z.leader}');
        }
        // Rang zuerst, Leader ohne Rang geschlossen am Ende
        final mitRang = s.zeilen.map((z) => z.stufe != null).toList();
        expect(mitRang.lastIndexOf(true), s.rang.length - 1);
      }
    });

    test('Kaputtes wird uebergangen, Unbrauchbares ergibt null', () {
      expect(MetaDaten.parse('kein json'), isNull);
      expect(MetaDaten.parse('{"sets":[]}'), isNull);
      final m = MetaDaten.parse(jsonEncode({
        'stand': '2026-12-26',
        'namen': {'A-1': 'Luffy', 'B-1': 7},
        'sets': [
          3,
          {'set': 'OP18', 'leader': [5, {'l': ''}, {'l': 'A-1', 's': 6, 'v': 4, 'st': 'S', 'g': [['B-1', 2, 1], ['x']]}], 'liste': [{'id': 1}]},
        ],
      }))!;
      final z = m.sets.single.zeilen.single;
      expect((z.partien, z.siegquote, z.duelle.length), (10, 0.6, 1));
      expect(m.namen, {'A-1': 'Luffy'});
      expect(m.sets.single.turnierListe, isEmpty);
      expect(m.minPartien, 30);
    });
  });

  group('MetaStore', () {
    late HttpServer server;
    late Directory ordner;
    var status = 200;
    var antwort = '';
    String stand(String tag) => jsonEncode({
          'stand': tag,
          'sets': [
            {'set': 'OP18', 'leader': [{'l': 'A-1', 's': 1, 'v': 1}]}
          ],
        });

    setUp(() async {
      status = 200;
      antwort = stand('2026-12-26');
      ordner = await Directory.systemTemp.createTemp('meta_test');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) {
        r.response.statusCode = status;
        r.response.write(antwort);
        r.response.close();
      });
    });
    tearDown(() async {
      await server.close(force: true);
      await ordner.delete(recursive: true);
    });
    MetaStore store() => MetaStore(url: 'http://127.0.0.1:${server.port}/meta.json', ordner: () async => ordner);

    test('abrufen legt den Stand ab, gespeichert liest ihn ohne Netz', () async {
      expect(await store().gespeichert(), isNull);
      expect((await store().abrufen())!.stand, '2026-12-26');
      expect((await store().gespeichert())!.stand, '2026-12-26');
    });

    test('Fehler und unbrauchbare Antworten lassen den alten Stand stehen', () async {
      await store().abrufen();
      status = 500;
      expect(await store().abrufen(), isNull);
      status = 200;
      antwort = '<html>';
      expect(await store().abrufen(), isNull);
      expect((await store().gespeichert())!.stand, '2026-12-26');
    });
  });

  test('echte Daten: die Rangliste steht in einem Bruchteil eines Bildaufbaus', () {
    final d = DeckData.parse(File('assets/decks.json').readAsStringSync())!;
    final m = MetaDaten.parse(File('assets/meta.json').readAsStringSync())!;
    leaderZeilen(m.sets.first, decks: d.decks, besitz: hat, karteVon: karteVon); // aufwaermen
    final uhr = Stopwatch()..start();
    const mal = 20;
    for (var i = 0; i < mal; i++) {
      final z = leaderZeilen(m.sets.first, decks: d.decks, besitz: hat, karteVon: karteVon);
      leaderOrdnen(z, const MetaFilter(), MetaSortierung.vorhanden);
    }
    final ms = uhr.elapsedMicroseconds / mal / 1000;
    printOnFailure('leaderZeilen + leaderOrdnen: ${ms.toStringAsFixed(2)} ms');
    expect(ms, lessThan(30));
  });
}
