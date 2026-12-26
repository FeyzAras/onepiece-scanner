import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/deck_model.dart';
import 'package:onepiece_scanner/druck_karte.dart';
import 'package:onepiece_scanner/meta_ordnung.dart';
import 'package:onepiece_scanner/my_decks.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_decks.dart';
import 'package:onepiece_scanner/spiel_meta.dart';
import 'package:onepiece_scanner/spiel_meta_ordnung.dart';

import 'hilfe/probe_deck.dart';
import 'hilfe/spiel_muster.dart';

void main() {
  final mtg = musterKatalog('mtg'), pkm = musterKatalog('pkm'), lor = musterKatalog('lor'), fw = musterKatalog('fw');
  final ff = musterKatalog('ff');

  MeinDeck deck(Map<String, int> karten, String format, {String? a, String? b}) =>
      probeDeck((leaderId: a, partnerId: b, karten: karten), format);

  group('Commander', () {
    test('genau 100 mit Commander, Farbidentitaet, Einzelstuecke', () {
      final gut = SpielRegeln.pruefen(deck({'CMM-396': 1, 'CMM-404': 1, 'LEA-295': 97}, 'commander', a: 'CMM-236'), mtg);
      expect(gut.meldungen, isEmpty);
      expect(gut.anzahl, 100);

      final schlecht = SpielRegeln.pruefen(deck({'CMM-400': 1, 'CMM-396': 2, 'LEA-295': 97}, 'commander', a: 'CMM-236'), mtg);
      expect(schlecht.jeKarte['CMM-400'], 'nicht in der Farbidentität');
      expect(schlecht.jeKarte['CMM-396'], 'höchstens 1× erlaubt');
      expect(schlecht.meldungen, contains(contains('1 Karten zu viel')));
    });

    test('Landidentitaet zaehlt: Boseiju ist gruen', () {
      final r = SpielRegeln.pruefen(deck({'NEO-266': 1}, 'commander', a: 'CMM-236'), mtg);
      expect(r.jeKarte['NEO-266'], 'nicht in der Farbidentität');
    });

    test('verschiedene Ausgaben derselben Karte zaehlen zusammen', () {
      final r = SpielRegeln.pruefen(deck({'CMM-396': 1, 'LEA-270': 1}, 'commander', a: 'CMM-236'), mtg);
      expect(r.jeKarte.keys, containsAll(['CMM-396', 'LEA-270']));
    });

    test('Partner erweitern die Farben, ohne Partner geht kein zweiter', () {
      final paar = SpielRegeln.pruefen(deck({'CMM-400': 1, 'NEO-266': 1}, 'commander', a: 'CMM-401', b: 'CMM-402'), mtg);
      expect(paar.jeKarte, isEmpty);
      expect(paar.meldungen.where((m) => m.contains('Partner')), isEmpty);
      final falsch = SpielRegeln.pruefen(deck({}, 'commander', a: 'CMM-401', b: 'CMM-236'), mtg);
      expect(falsch.meldungen, contains(contains('Partner')));
    });

    test('kein Commander, falscher Commander, Game Changer', () {
      expect(SpielRegeln.pruefen(deck({}, 'commander'), mtg).meldungen, contains('Es fehlt ein Commander.'));
      expect(SpielRegeln.pruefen(deck({}, 'commander', a: 'CMM-404'), mtg).meldungen, contains(contains('kann kein Commander sein')));
      expect(SpielRegeln.pruefen(deck({'CMM-405': 1}, 'commander', a: 'CMM-402'), mtg).hinweise.single, contains('Game Changer'));
    });
  });

  test('Magic 60 Karten: Bannliste, Vintage-Beschraenkung, Standardlaender frei', () {
    final modern = SpielRegeln.pruefen(deck({'LEA-161': 4, 'CMM-404': 4, 'NEO-302': 52}, 'modern'), mtg);
    expect(modern.gueltig, isTrue);
    expect(SpielRegeln.pruefen(deck({'LEA-161': 4}, 'standard'), mtg).jeKarte['LEA-161'], 'in Standard nicht erlaubt');
    final vintage = SpielRegeln.pruefen(deck({'LEA-270': 2, 'NEO-302': 58}, 'vintage'), mtg);
    expect(vintage.jeKarte['LEA-270'], 'höchstens 1× erlaubt');
  });

  test('Pokémon: Name zaehlt ueber Karten hinweg, Basis und ASS-KLASSE', () {
    final gut = SpielRegeln.pruefen(deck({'SV01-063': 4, 'SV01-191': 4, 'SV01-199': 1, 'SV01-257': 51}, 'standard'), pkm);
    expect(gut.meldungen, isEmpty);
    final zuViele = SpielRegeln.pruefen(deck({'SV01-063': 3, 'SWSH4-043': 2, 'SV01-257': 55}, 'expanded'), pkm);
    expect(zuViele.jeKarte.keys, containsAll(['SV01-063', 'SWSH4-043']));
    final ohne = SpielRegeln.pruefen(deck({'SV01-191': 4, 'SV01-199': 2, 'SV01-257': 54}, 'standard'), pkm);
    expect(ohne.meldungen, containsAll(['Es fehlt ein Basis-Pokémon.', 'Höchstens eine ASS-KLASSE-Karte je Deck.']));
    expect(SpielRegeln.pruefen(deck({'BASE1-4': 1}, 'standard'), pkm).jeKarte['BASE1-4'], contains('nicht erlaubt'));
    expect(SpielRegeln.pruefen(deck({'BASE1-4': 1}, 'frei'), pkm).jeKarte, isEmpty);
  });

  test('Lorcana: hoechstens zwei Tinten, Format', () {
    final r = SpielRegeln.pruefen(deck({'S1-42': 4, 'S1-128': 4, 'S1-1': 4}, 'infinity'), lor);
    expect(r.meldungen, contains(contains('3 Tinten')));
    expect(SpielRegeln.pruefen(deck({'S1-1': 4}, 'core'), lor).jeKarte['S1-1'], contains('nicht erlaubt'));
  });

  test('Final Fantasy: 50 Karten, drei je Nummer, Limit Break zaehlt extra', () {
    final r = SpielRegeln.pruefen(deck({'30-001': 2, '30-001-ALT': 1, '30-010': 3, '22-120': 3}, 'standard'), ff);
    expect(r.anzahl, 6);
    expect(r.jeKarte, isEmpty);
    expect(r.meldungen, ['Noch 44 Karten bis 50.']);
    expect(r.hinweise.single, contains('3 von 8 Limit-Break'));
    // Nachdruck und erste Ausgabe tragen hinten dieselbe Nummer
    final zuViel = SpielRegeln.pruefen(deck({'RE-137': 2, '16-099': 2}, 'standard'), ff);
    expect(zuViel.jeKarte, {'RE-137': 'höchstens 3× erlaubt', '16-099': 'höchstens 3× erlaubt'});
    final falsch = SpielRegeln.pruefen(deck({'C-001': 1, '22-120': 9}, 'standard'), ff);
    expect(falsch.jeKarte['C-001'], 'gehört nicht ins Deck');
    expect(falsch.meldungen, contains(contains('1 Limit-Break-Karte(n) zu viel')));
    // Zwei verschiedene Karten namens Cloud
    expect(SpielRegeln.pruefen(deck({'1-182': 3, '22-120': 3}, 'standard'), ff).jeKarte, isEmpty);
  });

  test('Fusion World: Leader zaehlt nicht mit, Farben des Leaders', () {
    final r = SpielRegeln.pruefen(deck({'FB01-010': 4, 'FB01-020': 1}, 'standard', a: 'FB01-001-ALT'), fw);
    expect(r.anzahl, 5);
    expect(r.jeKarte, {'FB01-020': 'Farbe passt nicht zum Leader'});
    expect(SpielRegeln.pruefen(deck({'FB01-001': 1}, 'standard', a: 'FB01-001'), fw).jeKarte['FB01-001'], 'gehört nicht ins Deck');
  });

  test('Die Kartensuche im Editor bietet nur an, was passt', () {
    final d = deck({}, 'commander', a: 'CMM-236');
    bool passt(String id) => SpielRegeln.passt(mtg.karte(id)!.karte, d, mtg);
    expect((passt('CMM-404'), passt('CMM-400'), passt('CMM-396')), (true, false, true));
  });

  test('Jedes Format der Ranglisten gehoert zu einem Format der App', () {
    for (final id in ['CMD', 'cEDH', 'ST', 'PI', 'MO', 'LE', 'VI', 'PAU', 'PREM', 'EDH']) {
      final f = DeckFormat.ausMeta(Spiel.magic, id);
      expect(DeckFormat.von(Spiel.magic).map((x) => x.id), contains(f), reason: id);
    }
    expect(DeckFormat.ausMeta(Spiel.pokemon, 'STANDARD'), 'standard');
  });

  group('Deckliste als Text', () {
    test('Magic: Ausgabe, Abschnitte, Sideboard bleibt draussen', () {
      final r = SpielDeckText.lesen(
        'Commander\n1 Krenko, Mob Boss (CMM) 236\n\nDeck\n1x Sol Ring (LEA) 270\n4 Blitzschlag\nMountain\n1 Quatschkarte\n\nSideboard\n2 Counterspell',
        mtg,
      );
      expect(r.kommandeure, ['CMM-236']);
      expect(r.karten, {'LEA-270': 1, 'LEA-161': 4, 'NEO-302': 1});
      expect(r.nichtErkannt, ['1 Quatschkarte']);
    });

    test('Final Fantasy: Nummer vorn oder in Klammern, eigene Schreibweise lesbar', () {
      final f = SpielDeckText.lesen('Forwards (6)\n3x Cloud (1-182L)\n3 Tifa\nBackups\n30-001H Auron\nLimit Break\n2 22-120H\n1 Cloud', ff);
      expect(f.karten, {'1-182': 3, 'RE-137': 3, '30-001': 1, '22-120': 2});
      expect(f.nichtErkannt, ['1 Cloud']);
      final text = SpielDeckText.schreiben(deck({'RE-137': 3, '1-182': 2}, 'standard'), ff);
      expect(text, '2 Cloud (1-182)\n3 Tifa (16-099)');
      expect(SpielDeckText.lesen(text, ff).karten, {'1-182': 2, '16-099': 3});
    });

    test('Pokémon und Fusion World', () {
      expect(SpielDeckText.lesen('Pokémon: 4\n4 Pikachu SVI 63\nTrainer: 4\n4 Rare Candy', pkm).karten, {'SV01-063': 4, 'SV01-191': 4});
      final f = SpielDeckText.lesen('1xFB01-001\n4xFB01-010', fw);
      expect(f.kommandeure, ['FB01-001']);
      expect(f.karten, {'FB01-010': 4});
    });

    test('Schreiben und wieder lesen ergibt dasselbe Deck', () {
      final d = deck({'LEA-270': 1, 'NEO-266-FOIL': 1, 'LEA-295': 30}, 'commander', a: 'CMM-236');
      final text = SpielDeckText.schreiben(d, mtg);
      expect(text, startsWith('Commander\n1 Krenko, Mob Boss (CMM) 236'));
      final r = SpielDeckText.lesen(text, mtg);
      expect(r.nichtErkannt, isEmpty);
      expect(r.kommandeure, ['CMM-236']);
      expect(r.karten.map((id, n) => MapEntry(mtg.karte(id)!.baseId, n)), {'LEA-270': 1, 'NEO-266': 1, 'LEA-295': 30});

      final p = deck({'SV01-063': 4, 'SV01-257': 10}, 'standard');
      expect(SpielDeckText.lesen(SpielDeckText.schreiben(p, pkm), pkm).karten, p.karten);
    });
  });

  group('Ranglisten', () {
    final meta = SpielMeta.parse(jsonEncode(musterMeta('mtg')))!;
    SpielMetaTafel tafel(String format, [int zeit = 0]) => SpielMetaTafel(mtg, meta, meta.zuFormat(format)[zeit]);
    int besitz(DruckKarte k) => {'Krenko, Mob Boss': 1, 'Lightning Bolt': 4, 'Goblin Guide': 4, 'Mountain': 20}[k.name] ?? 0;

    test('Commander: wenig gespielte erst ab der gewaehlten Grenze', () {
      final t = tafel('CMD');
      List<(String, int?)> namen(int min) =>
          [for (final z in t.zeilen(SpielMetaFilter(minPartien: min), SpielMetaSortierung.rangliste, besitzVon: besitz)) (z.meta.name, z.rang)];
      expect(namen(500), [('Tymna the Weaver', 1), ('Krenko, Mob Boss', 2)]);
      expect(namen(100), hasLength(3));
      expect(namen(2000), [('Krenko, Mob Boss', 1)]);
    });

    test('Filter nach Farbe, Suche und Besitz; der Rang bleibt der aus der ganzen Liste', () {
      final t = tafel('CMD');
      List<SpielMetaZeile> z(SpielMetaFilter f) => t.zeilen(f, SpielMetaSortierung.rangliste, besitzVon: besitz);
      expect(z(const SpielMetaFilter(farben: {'R'})).single.rang, 2);
      expect(z(const SpielMetaFilter(farben: {'W', 'B'})).single.meta.name, 'Tymna the Weaver');
      expect(z(const SpielMetaFilter(suche: 'kren')).single.rang, 2);
      expect(z(const SpielMetaFilter(farben: {'W', 'G'})), isEmpty);
    });

    test('Karten vorhanden zuerst, darin nach Rangliste', () {
      final z = tafel('CMD').zeilen(const SpielMetaFilter(), SpielMetaSortierung.vorhanden, besitzVon: besitz);
      expect(z.map((x) => x.meta.name), ['Krenko, Mob Boss', 'Tymna the Weaver']);
    });

    test('Turnierdeck: Abdeckung, unbekannte Karten zaehlen als fehlend, Bild', () {
      final t = tafel('MO');
      final z = t.tabelle.zeilen.first;
      final b = t.besitz(z, besitz)!;
      expect((b.owned, b.needed), (28, 30));
      expect(BesitzStufe.fuer(b), isNot(BesitzStufe.fuer(const DeckCoverage(0, 60))));
      expect(t.liste(t.decks(z).single).unbekannt.single.karte, 'Gibt es nicht');
      expect(t.bild(z), isNotNull);
      expect(t.bild(t.tabelle.zeilen[1])!.name, 'Counterspell', reason: 'ohne Liste nach dem Decknamen');
    });

    test('Siegquote sortieren nur, wo es eine gibt', () {
      expect(SpielMetaSortierung.fuer(MetaArt.anteil), isNot(contains(SpielMetaSortierung.quote)));
      expect(SpielMetaSortierung.fuer(MetaArt.commander), contains(SpielMetaSortierung.quote));
    });

    test('Quote je Commander fuer die Precons', () {
      final q = kommandeurQuoten(meta, mtg);
      expect(q[mtg.karte('CMM-236')!.gruppe]!.quote, 0.28);
      expect(kommandeurQuoten(null, mtg), isEmpty);
    });

    test('unsichere Adressen und kaputte Eintraege fallen weg', () {
      final m = SpielMeta.parse(jsonEncode({
        'stand': 'x',
        'formate': [
          {'id': 'A', 'name': 'A', 'art': 'anteil', 'url': 'javascript:alert(1)', 'liste': [{'n': 'X', 'st': 'S', 'u': 'http://x'}, 5, {'n': ''}]},
          {'id': 'B', 'art': 'gibtsnicht', 'liste': <Object>[]},
          7,
        ],
      }))!;
      expect(m.tabellen.single.url, isNull);
      expect(m.tabellen.single.zeilen.single.url, isNull);
      expect(SpielMeta.parse('nein'), isNull);
    });
  });

  test('Precon als Vorlage: Commander getrennt, Bedarf und Fehlendes', () {
    final p = Precon.parseAll(jsonEncode(musterPrecons))!.first;
    final a = ListenAbgleich.von(mtg, karten: p.karten, kommandeure: p.kommandeure);
    expect(a.unbekannt, isEmpty);
    final v = a.alsVorlage();
    expect((v.leaderId, v.partnerId, v.karten['LEA-295']), ('CMM-236', null, 97));
    final b = a.besitz((k) => k.name == 'Mountain' ? 40 : 0);
    expect((b.hat, b.braucht, b.fehlend['LEA-295']), (40, 100, 57));
    expect(p.anzahl, 100);
  });
}
