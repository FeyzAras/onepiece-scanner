// Abgleich mit den echten Katalogen eines Datenlaufs. Laeuft nur, wenn SPIEL_DATEN auf dessen
// Ordner zeigt (darin mtg/, pkm/, lor/, fw/, ff/):
//
//   $env:SPIEL_DATEN = 'C:\...\daten'; flutter test test/spiel_echt_test.dart
//
// Erkannt wird simulierter Text, wie ihn die Texterkennung liefert: Name, Regeltext, die kleine
// Zeile unten. Jede Karte einer Stichprobe muss sich selbst wiederfinden.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/druck_karte.dart';
import 'package:onepiece_scanner/spiel_daten.dart';
import 'package:onepiece_scanner/spiel_decks.dart';
import 'package:onepiece_scanner/spiel_matcher.dart';
import 'package:onepiece_scanner/spiel_meta.dart';

import 'hilfe/probe_deck.dart';

void main() {
  final ordner = Platform.environment['SPIEL_DATEN'];
  final ohne = ordner == null ? 'SPIEL_DATEN nicht gesetzt' : false;

  String? lies(String spiel, String datei) {
    final f = File('$ordner/$spiel/$datei.json.gz');
    return f.existsSync() ? SpielLager.entpacke(f.readAsBytesSync()) : null;
  }

  final kataloge = <String, SpielKatalog>{};
  SpielKatalog katalog(String id) => kataloge[id] ??= () {
        final roh = lies(id, 'katalog')!;
        final uhr = Stopwatch()..start();
        final k = SpielKatalog.parse(roh)!;
        // ignore: avoid_print
        print('$id: ${k.karten.length} Drucke, ${k.spielkarten.length} Karten, ${k.sets.length} Sets in ${uhr.elapsedMilliseconds} ms');
        return k;
      }();

  List<DruckKarte> probe(SpielKatalog k, int n, bool Function(DruckKarte d) nur) {
    final alle = k.karten.where(nur).toList()..shuffle(Random(7));
    return alle.take(n).toList();
  }

  void pruefe(String was, List<DruckKarte> karten, SpielMatcher m, String Function(DruckKarte d) text,
      {required double karteMin, required double druckMin}) {
    var karteOk = 0, druckOk = 0, sicherFalsch = 0;
    final falsch = <String>[];
    final uhr = Stopwatch()..start();
    for (final d in karten) {
      final r = m.match(text(d)).match;
      final k = r?.card as DruckKarte?;
      if (k != null && k.karte == d.karte) karteOk++;
      if (k?.id == d.id) {
        druckOk++;
      } else {
        if (r != null && r.sicher) sicherFalsch++;
        if (falsch.length < 6) falsch.add('${d.id} ${d.name} -> ${k?.id} ${k?.name} (${r?.punkte})');
      }
    }
    final n = karten.length;
    // ignore: avoid_print
    print('$was: Karte ${(karteOk / n * 100).toStringAsFixed(1)} %, Ausgabe ${(druckOk / n * 100).toStringAsFixed(1)} %, '
        'sicher, aber falsch ${(sicherFalsch / n * 100).toStringAsFixed(1)} %, ${(uhr.elapsedMicroseconds / n / 1000).toStringAsFixed(1)} ms je Bild'
        '${falsch.isEmpty ? '' : '\n    ${falsch.join('\n    ')}'}');
    expect(karteOk / n, greaterThanOrEqualTo(karteMin), reason: was);
    expect(druckOk / n, greaterThanOrEqualTo(druckMin), reason: was);
  }

  group('Magic', skip: ohne, () {
    late SpielKatalog k;
    late SpielMatcher m;
    setUpAll(() {
      k = katalog('mtg');
      m = SpielMatcher(k);
    });
    String seltenheit(DruckKarte d) => d.rarity;
    const regel = 'Whenever this creature attacks, draw a card.\nSacrifice a Treasure: Add one mana of any color.';

    test('moderner Rahmen: Name und Zeile unten links', () {
      pruefe(
        'mit Setzeile',
        probe(k, 1500, (d) => d.set.jahr >= 2015),
        m,
        (d) => '${d.name.split(' // ').first}\n${d.typText}\n$regel\n${seltenheit(d)} ${d.nr.padLeft(4, '0')}\n${d.set.code} • EN  Some Artist\n™ & © ${d.set.jahr} Wizards of the Coast',
        karteMin: 0.98,
        druckMin: 0.93,
      );
    });

    test('Name allein: Karte steht fest, Ausgabe ist nicht sicher', () {
      pruefe(
        'nur Name',
        probe(k, 800, (_) => true),
        m,
        (d) => '${d.name.split(' // ').first}\n${d.typText}\n$regel',
        karteMin: 0.97,
        druckMin: 0,
      );
    });

    test('Name mit Lesefehler', () {
      pruefe(
        'ein Buchstabe falsch',
        probe(k, 300, (d) => d.name.length >= 9 && !d.name.contains('//')),
        m,
        (d) {
          final i = d.name.length ~/ 2;
          return '${d.name.replaceRange(i, i + 1, d.name[i] == 'l' ? 'i' : 'l')}\n${d.typText}\n$regel';
        },
        karteMin: 0.9,
        druckMin: 0,
      );
    });

    test('Setzeile ohne Namen', () {
      pruefe(
        'nur Setzeile',
        probe(k, 800, (d) => d.set.jahr >= 2015 && RegExp(r'^\d+$').hasMatch(d.nr)),
        m,
        (d) => '${seltenheit(d)} ${d.nr.padLeft(4, '0')}\n${d.set.code} • EN  Some Artist',
        karteMin: 0.9,
        druckMin: 0.85,
      );
    });

    test('Suche', () {
      final uhr = Stopwatch()..start();
      final sol = k.suchen('sol ring');
      // ignore: avoid_print
      print('Suche "sol ring": ${sol.length} in ${uhr.elapsedMilliseconds} ms');
      expect(sol.first.name, 'Sol Ring');
      uhr.reset();
      final p = k.pruefer('dragon neo');
      final n = k.karten.where(p).length;
      // ignore: avoid_print
      print('Pruefer "dragon neo": $n in ${uhr.elapsedMilliseconds} ms');
      expect(n, greaterThan(3));
      expect(k.suchen('blitzschlag').first.name, 'Lightning Bolt');
      expect(k.suchen('neo 266').any((d) => d.set.code == 'NEO' && d.nr == '266'), isTrue);
    });

    test('Precons: alle Karten bekannt, Commander-Decks regelgerecht', () {
      final precons = Precon.parseAll(lies('mtg', 'precons')!)!;
      var unbekannt = 0, commander = 0, gueltig = 0;
      final fehler = <String>[];
      for (final p in precons) {
        final a = ListenAbgleich.von(k, karten: p.karten, kommandeure: p.kommandeure);
        unbekannt += a.unbekannt.length;
        if (p.art != 'Commander') continue;
        commander++;
        final v = a.alsVorlage();
        final deck = probeDeck(v, 'commander');
        final r = SpielRegeln.pruefen(deck, k);
        r.gueltig ? gueltig++ : fehler.add('${p.name}: ${r.meldungen.join(' ')}');
      }
      // ignore: avoid_print
      print('Precons ${precons.length}, unbekannt $unbekannt, Commander $commander, gueltig $gueltig\n  ${fehler.take(12).join('\n  ')}');
      expect(unbekannt, 0);
      expect(gueltig / commander, greaterThan(0.9));
    });
  });

  group('Pokémon', skip: ohne, () {
    late SpielKatalog k;
    late SpielMatcher m;
    setUpAll(() {
      k = katalog('pkm');
      m = SpielMatcher(k);
    });

    test('Nummer mit Gesamtzahl und Name', () {
      pruefe(
        'Nummer und Name',
        probe(k, 1500, (d) => d.set.gesamt > 0 && RegExp(r'^\d+$').hasMatch(d.nr)),
        m,
        (d) => 'BASIC\n${d.name} HP 120\nFlamethrower 90\nDiscard an Energy.\nIllus. Someone\n${d.nr}/${'${d.set.gesamt}'.padLeft(3, '0')}\n©${d.set.jahr} Pokémon',
        karteMin: 0.98,
        druckMin: 0.97,
      );
    });

    test('Deutsche Karte mit Setkuerzel', () {
      pruefe(
        'deutsch mit Kuerzel',
        probe(k, 1000, (d) => d.set.gesamt > 0 && d.set.kuerzel.length == 3 && d.set.jahr >= 2023 && RegExp(r'^\d+$').hasMatch(d.nr)),
        m,
        (d) => 'BASIS\n${d.nameDe ?? d.name} KP 120\n${d.set.kuerzel} DE ${d.nr}/${'${d.set.gesamt}'.padLeft(3, '0')}\n©${d.set.jahr}',
        karteMin: 0.98,
        druckMin: 0.97,
      );
    });

    test('Listen der Turniere sind regelgerecht', () {
      final meta = SpielMeta.parse(lies('pkm', 'meta')!)!;
      var decks = 0, gueltig = 0;
      final fehler = <String>[];
      meta.decks.forEach((schluessel, liste) {
        for (final d in liste) {
          final a = ListenAbgleich.von(k, karten: d.karten);
          final r = SpielRegeln.pruefen(probeDeck(a.alsVorlage(), schluessel.startsWith('STANDARD') ? 'standard' : 'expanded'), k);
          decks++;
          r.gueltig ? gueltig++ : fehler.add('$schluessel: ${r.meldungen.join(' ')} ${r.jeKarte.keys.take(3).join(',')}');
        }
      });
      // ignore: avoid_print
      print('Decks $decks, gueltig $gueltig\n  ${fehler.take(10).join('\n  ')}');
      expect(gueltig / decks, greaterThan(0.9));
    });
  });

  group('Lorcana', skip: ohne, () {
    late SpielKatalog k;
    late SpielMatcher m;
    setUpAll(() {
      k = katalog('lor');
      m = SpielMatcher(k);
    });

    test('Zeile unten links', () {
      pruefe(
        'Nummer, Sprache, Set',
        probe(k, 1500, (d) => d.set.gesamt > 0 && RegExp(r'^\d+$').hasMatch(d.nr)),
        m,
        (d) => '${d.name.split(' - ').join('\n')}\nStoryborn • Hero\n${d.nr}/${d.set.gesamt} • EN • ${d.set.code.replaceFirst('S', '')}\n©Disney',
        karteMin: 0.99,
        druckMin: 0.99,
      );
    });
  });

  group('Fusion World', skip: ohne, () {
    late SpielKatalog k;
    late SpielMatcher m;
    setUpAll(() {
      k = katalog('fw');
      m = SpielMatcher(k);
    });

    test('Kartennummer', () {
      pruefe(
        'Nummer',
        probe(k, 1500, (d) => !d.alt && RegExp(r'^\d+$').hasMatch(d.nr)),
        m,
        (d) => '${d.name}\nBATTLE\n${d.id.replaceFirst('0', 'O')} ${d.rarity}\n©BIRD STUDIO',
        karteMin: 0.97,
        druckMin: 0.95,
      );
    });
  });

  group('Final Fantasy', skip: ohne, () {
    late SpielKatalog k;
    late SpielMatcher m;
    setUpAll(() {
      k = katalog('ff');
      m = SpielMatcher(k);
    });
    bool grund(DruckKarte d) => !d.alt && RegExp(r'^\d+$').hasMatch(d.nr) && RegExp(r'^(\d+|RE|PR)$').hasMatch(d.set.code);
    // Aufgedruckt ist "Re-137C/16-099C", bei der ersten Ausgabe nur "16-099C"
    String nummer(DruckKarte d) {
      final vorn = '${{'RE': 'Re'}[d.set.code] ?? d.set.code}-${d.nr}${d.rarity.isEmpty ? '' : d.rarity[0]}';
      return d.id == d.karte.nummer || d.karte.nummer.isEmpty ? vorn : '$vorn/${d.karte.nummer}${d.rarity.isEmpty ? '' : d.rarity[0]}';
    }

    test('Name und Kartennummer', () {
      pruefe(
        'Name und Nummer',
        probe(k, 2000, grund),
        m,
        (d) => '${ohneKlammern(d.name)}\nForward SOLDIER VII\nWhen ${ohneKlammern(d.name)} enters the field, draw 1 card.\n${nummer(d)}\n7000\n© SQUARE ENIX',
        karteMin: 0.98,
        druckMin: 0.97,
      );
    });

    test('Nummer allein', () {
      pruefe('nur Nummer', probe(k, 1000, grund), m, (d) => 'Forward SOLDIER VII\n${nummer(d)}\n7000', karteMin: 0.97, druckMin: 0.96);
    });
  });

  test('CardMatcher-Schnittstelle: jede Karte ist ueber ihre ID wiederzufinden', skip: ohne, () {
    for (final id in ['mtg', 'pkm', 'lor', 'fw', 'ff']) {
      final CardMatcher m = SpielMatcher(katalog(id));
      for (final d in probe(katalog(id), 3000, (_) => true)) {
        expect(m.byId(d.id), same(d));
        final f = d.alsFoil();
        if (f != null) expect(m.byId(f.id)?.id, f.id);
      }
    }
  });
}
