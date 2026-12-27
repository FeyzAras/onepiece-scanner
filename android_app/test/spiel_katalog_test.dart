import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/druck_karte.dart';
import 'package:onepiece_scanner/preis_alarm.dart';
import 'package:onepiece_scanner/spiel.dart';
import 'package:onepiece_scanner/spiel_matcher.dart';

import 'hilfe/spiel_muster.dart';

void main() {
  test('Spiele: feste Kennungen, One Piece ohne Anhang', () {
    // Diese Kennungen stecken in Speicherschluesseln auf den Geraeten
    expect(Spiel.alle.map((s) => s.id), ['op', 'mtg', 'pkm', 'lor', 'fw', 'ff']);
    expect(Spiel.onePiece.bereich, '');
    expect(Spiel.magic.bereich, '_mtg');
    expect(Spiel.finde('xyz'), isNull);
    for (final s in Spiel.alle) {
      expect(File(s.logo).existsSync(), isTrue, reason: 'Logo fehlt: ${s.logo}');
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

    test('Sprache: das Kuerzel hinter dem Set, sonst der Name', () {
      (Sprache?, bool) sprache(String spiel, String text) {
        final r = lies(spiel, text).match!;
        return (r.sprache, r.spracheSicher);
      }

      expect(sprache('mtg', 'Sol Ring\nArtifact\nU 0396\nCMM • JP  Mike Bierek\n™ & © 2023 Wizards'), (Sprache.ja, true));
      expect(sprache('mtg', 'Blitzschlag\nSpontanzauber\n© 1993 Wizards'), (Sprache.de, true));
      expect(sprache('mtg', 'Lightning Bolt\nInstant\n© 1993 Wizards'), (Sprache.en, false));
      expect(sprache('mtg', 'Sol Ring\nArtifact'), (null, false), reason: 'heisst auf Deutsch vielleicht genauso');
      expect(sprache('pkm', 'Pikachu KP 60\nSVI DE 063/198\n©2023'), (Sprache.de, true));
      expect(sprache('pkm', 'Pikachu PV 60\nSVI IT 063/198\n©2023'), (Sprache.it, true));
      expect(sprache('pkm', 'Glurak 120 KP\n4/102\n©1999'), (Sprache.de, true));
      expect(sprache('pkm', 'Charizard 120 HP\n4/102\n©1999'), (Sprache.en, false));
      expect(sprache('lor', 'ELSA\nSchneekönigin\n42/204 • DE • 1'), (Sprache.de, true));
      expect(sprache('lor', 'ELSA\nSnow Queen\n42/204 • EN • 1'), (Sprache.en, true));
      expect(sprache('fw', 'SON GOKU\nFB01-001 L'), (null, false));
      expect(sprache('ff', 'Tifa\nRe-137C/16-099C'), (null, false));
    });

    test('Fusion World: Nummer mit Lesefehler, Alt-Art zur Wahl, Masters-Hinweis', () {
      final r = lies('fw', 'SON GOKU\nFBO1-OO1 L').match!;
      expect(r.card.id, 'FB01-001');
      expect(r.variants.map((v) => v.id), ['FB01-001', 'FB01-001-ALT']);
      expect(lies('fw', 'Vegeta\nBT12-034 SR').hinweis, contains('Masters'));
    });

    test('Final Fantasy: Nummer unten, Nachdruck mit zwei Nummern, Lesefehler', () {
      final r = lies('ff', 'AURON\nBackup  Guardian  X\nSQUARE ENIX CO., LTD.\n3O-OO1H').match!;
      expect((r.card.id, r.nameConfirmed, r.sicher, r.artwork), ('30-001', true, true, ArtworkPick.fallback));
      expect(r.variants.map((v) => v.id), ['30-001', '30-001-ALT']);
      final re = lies('ff', 'Tifa\nRe-137C/16-099C').match!;
      expect((re.card.id, re.sicher, re.artwork), ('RE-137', true, ArtworkPick.byImage));
      // Vorn unlesbar: Es ist trotzdem der Nachdruck, nur nicht mehr sicher
      final halb = lies('ff', 'Tifa\nR-I37C/16-099C').match!;
      expect((halb.card.id, halb.sicher), ('RE-137', false));
      expect(lies('ff', 'Ifrit\nSummon\n30-O10R').match!.card.id, '30-010', reason: 'der Zusatz (XVI) steht nicht auf der Karte');
    });

    test('Final Fantasy: ohne Name zaehlt der Buchstabe, ein fremder Name widerspricht', () {
      final r = lies('ff', 'unlesbar\n1-182L').match!;
      expect((r.card.id, r.sicher), ('1-182', false));
      expect(lies('ff', 'unlesbar\n1-182').match, isNull);
      expect(lies('ff', 'Tifa\n1-182L').match, isNull);
      expect(lies('ff', 'Auron\nBackup').nameOnlyHint, 'Auron');
      expect(lies('ff', 'Auron\n99-001H').match, isNull);
    });

    test('ID in beliebigem Text', () {
      expect(SpielMatcher(musterKatalog('ff')).findNumber('Tifa 16-099C NM'), '16-099');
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

    test('Fassungen: Full Art mit eigener Foil bleibt bei sich', () {
      final m = SpielMatcher(musterKatalog('ff'));
      final foil = m.byId('30-001-ALT-FOIL')!;
      expect((foil.baseId, foil.motivName), ('30-001', 'Full Art · Foil'));
      expect(m.variantsOf(foil).map((k) => k.id), ['30-001-ALT', '30-001-ALT-FOIL']);
      expect(m.variantsOf(m.byId('30-001-FOIL')!).map((k) => k.id), ['30-001', '30-001-FOIL']);
    });
  });

  test('abstandHoechstens', () {
    expect(abstandHoechstens('lightning', 'lightnlng', 1), isTrue);
    expect(abstandHoechstens('lightning', 'lghtnlng', 1), isFalse);
    expect(abstandHoechstens('lightning', 'lghtnlng', 2), isTrue);
    expect(abstandHoechstens('abc', 'abcd', 1), isTrue);
    expect(abstandHoechstens('abc', 'xyz', 2), isFalse);
  });

  test('Vorauswahl nach Buchstaben verliert keinen aehnlichen Namen', () {
    final zufall = Random(11);
    const zeichen = 'abcdefghijklmnopqrstuvwxyz0123456789 ';
    String z() => zeichen[zufall.nextInt(zeichen.length)];
    for (var i = 0; i < 20000; i++) {
      final a = [for (var n = 0; n < 6 + zufall.nextInt(20); n++) z()];
      final b = [...a];
      final fehler = 1 + zufall.nextInt(2);
      for (var f = 0; f < fehler; f++) {
        final wo = zufall.nextInt(b.length);
        switch (zufall.nextInt(3)) {
          case 0:
            b[wo] = z();
          case 1:
            b.removeAt(wo);
          default:
            b.insert(wo, z());
        }
      }
      final x = a.join(), y = b.join();
      expect(abstandHoechstens(x, y, fehler), isTrue, reason: '$x / $y');
      expect(maskenAbstandHoechstens(buchstabenMaske(x), buchstabenMaske(y), 2 * fehler), isTrue, reason: '$x / $y');
    }
  });
}
