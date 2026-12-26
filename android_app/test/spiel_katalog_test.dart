import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/druck_karte.dart';
import 'package:onepiece_scanner/preis_alarm.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_matcher.dart';

import 'hilfe/spiel_muster.dart';

void main() {
  test('Spiele: feste Kennungen, One Piece ohne Anhang', () {
    // Diese Kennungen stecken in Speicherschluesseln auf den Geraeten
    expect(Spiel.alle.map((s) => s.id), ['op', 'mtg', 'pkm', 'lor', 'fw']);
    expect(Spiel.onePiece.bereich, '');
    expect(Spiel.magic.bereich, '_mtg');
    expect(Spiel.finde('xyz'), isNull);
    for (final s in Spiel.alle) {
      expect(s.farbWerte.keys, containsAll(s.farbNamen.keys), reason: '${s.id}: jede Farbe hat einen Farbton');
      for (final l in s.metaLinks) {
        expect(l.url, startsWith('https://'));
      }
    }
  });

  test('Der Preisalarm in Kotlin kennt dieselben Spiele', () {
    final kt = File('android/app/src/main/kotlin/de/feyzaras/onepiece_scanner/PreisAlarmSpiele.kt').readAsStringSync();
    for (final s in Spiel.alle) {
      expect(kt.contains('id = "${s.id}"') || kt.contains('neu("${s.id}"'), isTrue, reason: s.id);
      final ziel = s.istOnePiece ? PreisAlarmKanal.zielPreise : '${PreisAlarmKanal.zielPreise}:${s.id}';
      expect(PreisAlarmKanal.spielZumZiel(ziel), same(s));
    }
    expect(PreisAlarmKanal.spielZumZiel('etwas'), isNull);
    expect(PreisAlarmKanal.spielZumZiel('preisaenderungen:xyz'), isNull);
  });

  group('Katalog', () {
    test('kaputt oder fremd ergibt null', () {
      expect(SpielKatalog.parse('{}'), isNull);
      expect(SpielKatalog.parse('nein'), isNull);
      expect(SpielKatalog.parse(jsonEncode({...musterKataloge['mtg']!, 'v': 2})), isNull);
      expect(SpielKatalog.parse(jsonEncode({...musterKataloge['mtg']!, 'spiel': 'xyz'})), isNull);
    });

    test('Karten, Foils und reine Foil-Drucke', () {
      final k = musterKatalog('mtg');
      final b = k.karte('neo-266')!;
      expect((b.name, b.nameDe, b.set.code, b.idProduct), ('Boseiju, Who Endures', 'Boseiju, die Überdauernde', 'NEO', 600001));
      final foil = k.karte('NEO-266-FOIL')!;
      expect((foil.id, foil.baseId, foil.foil, foil.idProduct, foil.motivName), ('NEO-266-FOIL', 'NEO-266', true, 600002, 'Foil'));
      expect(k.karte('NEO-266-FOIL'), same(foil), reason: 'dieselbe Karte bleibt dasselbe Objekt');
      // Nur als Foil gedruckt: ohne Endung, eine Fassung
      expect(k.karte('NEO-412-FOIL'), same(k.karte('NEO-412')));
      expect(k.karte('NEO-412')!.motivName, 'nur Foil');
      expect(k.karte('NEO-302-FOIL'), isNull);
      expect(k.karte('XXX-1'), isNull);
      expect(b.img, 'https://cards.scryfall.io/normal/front/a/1/a1b2-neo266.jpg');
    });

    test('Produktnummern: Foil mit eigener Nummer, geteilte Nummer gilt der normalen', () {
      final k = musterKatalog('mtg');
      expect(k.produkt(600002)!.id, 'NEO-266-FOIL');
      expect(k.produkt(600001)!.id, 'NEO-266');
      expect(k.produkt(700001)!.id, 'CMM-236');
      expect(k.produkt(1234), isNull);
    });

    test('Suche: deutsch, Set und Nummer, bester Treffer zuerst', () {
      final k = musterKatalog('mtg');
      expect(k.suchen('blitzschlag').single.name, 'Lightning Bolt');
      expect(k.suchen('sol ring').first.set.code, 'CMM');
      expect(k.suchen('sol ring lea').single.id, 'LEA-270');
      expect(k.suchen('neo 266').single.id, 'NEO-266');
      expect(k.suchen('xyzzy'), isEmpty);
      final p = k.pruefer('mythic');
      expect(k.karten.where(p).map((d) => d.id), containsAll(['CMM-236', 'CMM-401']));
    });

    test('Name aus Decklisten: Doppelkarten, mehrdeutige Namen', () {
      final k = musterKatalog('mtg');
      expect(k.zumNamen('Fire // Ice')!.name, 'Fire // Ice');
      expect(k.zumNamen('Fire/Ice')!.name, 'Fire // Ice');
      expect(k.zumNamen('Fire')!.name, 'Fire // Ice');
      expect(musterKatalog('pkm').zumNamen('Pikachu'), isNull, reason: 'zwei verschiedene Karten heissen so');
    });

    test('Vorzeigedruck: neueste erschienene mit normaler Fassung', () {
      final k = musterKatalog('mtg');
      final ring = k.zumNamen('Sol Ring')!;
      expect(SpielKatalog.vorzeigedruck(ring).id, 'CMM-396');
      expect(SpielKatalog.vorzeigedruck(ring, heute: '2000-01-01').id, 'LEA-270');
    });

    test('falte und nummerKurz', () {
      expect(falte("Urza's Saga"), 'urzas saga');
      expect(falte('Pokémon-Fänger (Ex)'), 'pokemon fanger ex');
      expect(nummerKurz('080'), '80');
      expect(nummerKurz('TG07'), 'TG7');
    });
  });

  group('Erkennung', () {
    MatchOutcome lies(String spiel, String text) => SpielMatcher(musterKatalog(spiel)).match(text);

    test('Magic: Zeile unten links nennt die Ausgabe', () {
      final r = lies('mtg', 'Sol Ring\nArtifact\nAdd two colorless mana.\nU 0396\nCMM • EN  Mike Bierek\n™ & © 2023 Wizards').match!;
      expect((r.card.id, r.sicher), ('CMM-396', true));
    });

    test('Magic: Name allein ist die Karte, aber keine sichere Ausgabe', () {
      final r = lies('mtg', 'Sol Ring\nArtifact\nAdd two colorless mana.').match!;
      expect((r.card.name, r.sicher), ('Sol Ring', false));
      expect(r.variants, hasLength(2));
    });

    test('Magic: Copyright-Jahr entscheidet bei alten Karten, deutscher Name geht', () {
      expect(lies('mtg', 'Blitzschlag\nSpontanzauber\n© 1993 Wizards').match!.card.id, 'LEA-161');
      expect(lies('mtg', 'Lightnlng Bolt\nInstant').match!.card.name, 'Lightning Bolt');
    });

    test('Magic: fremder Text ergibt nichts', () {
      expect(lies('mtg', 'Einkaufsliste\nMilch\nBrot').match, isNull);
      expect(lies('mtg', '').match, isNull);
    });

    test('Pokémon: Nummer mit Gesamtzahl, Kuerzel und deutschem Namen', () {
      expect(lies('pkm', 'Pikachu KP 60\nSVI DE 063/198\n©2023').match!.card.id, 'SV01-063');
      expect(lies('pkm', 'Glurak 120 KP\n4/102\n©1999').match!.card.id, 'BASE1-4');
    });

    test('Pokémon: Name einer anderen Karte im Bild - Nummer falsch gelesen', () {
      final r = lies('pkm', 'Charizard HP 120\n063/198');
      expect(r.match, isNull);
      expect(r.nameOnlyHint, isNotNull);
    });

    test('Lorcana: letzte Zahl ist das Set', () {
      expect(lies('lor', 'ELSA\nSnow Queen\n42/204 • EN • 1').match!.card.id, 'S1-42');
      expect(lies('lor', 'MICKEY MOUSE\nBrave Little Tailor\n42/204 • EN • 2').match!.card.id, 'S2-42');
    });

    test('Fusion World: Nummer mit Lesefehler, Alt-Art zur Wahl, Masters-Hinweis', () {
      final r = lies('fw', 'SON GOKU\nFBO1-OO1 L').match!;
      expect(r.card.id, 'FB01-001');
      expect(r.variants.map((v) => v.id), ['FB01-001', 'FB01-001-ALT']);
      expect(lies('fw', 'Vegeta\nBT12-034 SR').hinweis, contains('Masters'));
    });

    test('ID in beliebigem Text', () {
      expect(SpielMatcher(musterKatalog('mtg')).findNumber('Boseiju NEO 266 NM'), 'NEO-266');
      expect(SpielMatcher(musterKatalog('fw')).findNumber('4x FB01-010'), 'FB01-010');
      expect(SpielMatcher(musterKatalog('fw')).findNumber('nichts'), isNull);
    });

    test('Fassungen: normal und Foil', () {
      final m = SpielMatcher(musterKatalog('mtg'));
      expect(m.variantsOf(m.byId('NEO-266-FOIL')!).map((k) => k.id), ['NEO-266', 'NEO-266-FOIL']);
      expect(m.variantsOf(m.byId('NEO-302')!).map((k) => k.id), ['NEO-302']);
      expect(m.ausgabenVon(m.byId('CMM-396')!).map((k) => k.id), ['CMM-396', 'LEA-270']);
    });
  });

  test('abstandHoechstens', () {
    expect(abstandHoechstens('lightning', 'lightnlng', 1), isTrue);
    expect(abstandHoechstens('lightning', 'lghtnlng', 1), isFalse);
    expect(abstandHoechstens('lightning', 'lghtnlng', 2), isTrue);
    expect(abstandHoechstens('abc', 'abcd', 1), isTrue);
    expect(abstandHoechstens('abc', 'xyz', 2), isFalse);
  });
}
