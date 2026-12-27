import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/angaben.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/scan_ablauf.dart';

import 'hilfe/spiel_muster.dart';

/// Wann eine gelesene Karte in die Sammlung geht. Alles mit vorgegebener Uhrzeit.
void main() {
  final fw = musterKatalog('fw'), ff = musterKatalog('ff');
  final start = DateTime(2026, 12, 26, 12);
  DateTime t(int ms) => start.add(Duration(milliseconds: ms));

  MatchResult lesung(String id, {bool sicher = true, ArtworkPick artwork = ArtworkPick.fallback, int punkte = 0}) {
    final k = (id.startsWith('FB') ? fw : ff).karte(id)!;
    return MatchResult(k, true, k.karte.drucke, artwork, sicher: sicher, punkte: punkte);
  }

  /// [n] Bilder, auf denen keine Karte zu lesen war.
  void leer(ScanAblauf a, int n) {
    for (var i = 0; i < n; i++) {
      a.nichtsGelesen();
    }
  }

  test('Zwei Lesungen genuegen, eine nicht', () {
    final a = ScanAblauf(vieleAusgaben: false);
    expect(a.gelesen(lesung('FB01-010'), t(0)).stand, ScanStand.pruefe);
    expect(a.pruefling(t(100)), isNotNull);
    expect(a.gelesen(lesung('FB01-010'), t(150)).stand, ScanStand.fertig);
    expect(a.pruefling(t(160)), isNull);
  });

  test('Sprache: eine sichere Lesung genuegt, auch wenn das letzte Bild sie nicht zeigt', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010').mitSprache(Sprache.de, sicher: true), t(0));
    final r = a.gelesen(lesung('FB01-010').mitSprache(Sprache.en, sicher: false), t(150));
    expect((r.stand, r.treffer.sprache, r.treffer.spracheSicher), (ScanStand.fertig, Sprache.de, true));
    leer(a, 7);
    a.gelesen(lesung('FB01-010'), t(5000));
    expect(a.gelesen(lesung('FB01-010'), t(5200)).treffer.sprache, isNull, reason: 'die Sprache der vorigen Karte zaehlt nicht');
  });

  test('Eine falsche Lesung dazwischen setzt nicht zurueck', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    expect(a.gelesen(lesung('FB01-020'), t(300)).stand, ScanStand.pruefe);
    final r = a.gelesen(lesung('FB01-010'), t(600));
    expect((r.stand, r.treffer.card.id), (ScanStand.fertig, 'FB01-010'));
  });

  test('Zwei Karten im Wechsel: Es muss eine vorn liegen', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    a.gelesen(lesung('FB01-020'), t(100));
    expect(a.gelesen(lesung('FB01-020'), t(200)).stand, ScanStand.fertig);
  });

  test('Bleibt sie liegen, kommt sie nicht noch einmal dazu - auch nach Minuten nicht', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    a.gelesen(lesung('FB01-010'), t(150));
    for (var ms = 500; ms < 120000; ms += 500) {
      expect(a.gelesen(lesung('FB01-010'), t(ms)).stand, ScanStand.schonDa);
    }
    expect(a.liegtNoch(t(120000)), isTrue);
    // Weggenommen und wieder hingelegt: ein zweites Exemplar
    leer(a, 7);
    expect(a.liegtNoch(t(123000)), isFalse);
    expect(a.gelesen(lesung('FB01-010'), t(123000)).stand, ScanStand.pruefe);
    expect(a.gelesen(lesung('FB01-010'), t(123200)).stand, ScanStand.fertig);
  });

  test('Kurz weg genuegt nicht: mindestens fuenf Sekunden', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    a.gelesen(lesung('FB01-010'), t(150));
    expect(a.gelesen(lesung('FB01-010'), t(3500)).stand, ScanStand.schonDa);
  });

  test('Die naechste Karte geht sofort', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    a.gelesen(lesung('FB01-010'), t(150));
    expect(a.gelesen(lesung('FB01-020'), t(700)).stand, ScanStand.pruefe);
    expect(a.gelesen(lesung('FB01-020'), t(850)).stand, ScanStand.fertig);
  });

  test('Ausgabe unklar: vier Lesungen - es sei denn, sie wird vorher lesbar', () {
    final a = ScanAblauf(vieleAusgaben: true);
    for (final ms in [0, 1200, 2400]) {
      expect(a.gelesen(lesung('16-099', sicher: false), t(ms)).stand, ScanStand.pruefe);
    }
    // Auf einem langsamen Handy liegen vier Lesungen fast fuenf Sekunden auseinander
    expect(a.gelesen(lesung('16-099', sicher: false), t(4800)).stand, ScanStand.fertig);

    final b = ScanAblauf(vieleAusgaben: true);
    b.gelesen(lesung('16-099', sicher: false), t(0));
    final r = b.gelesen(lesung('RE-137', punkte: 5), t(400));
    expect((r.stand, r.treffer.card.id), (ScanStand.fertig, 'RE-137'), reason: 'dieselbe Karte, die bessere Lesung gilt');
  });

  test('Alte Lesungen verfallen', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    leer(a, 10);
    expect(a.pruefling(t(4400)), isNull);
    expect(a.gelesen(lesung('FB01-010'), t(4500)).stand, ScanStand.pruefe);
  });

  test('Sehr langsames Handy: elf Sekunden je Bild, die Karte kommt trotzdem an - und nur einmal', () {
    final a = ScanAblauf(vieleAusgaben: true);
    final staende = [
      for (var i = 0; i < 12; i++) a.gelesen(lesung('16-099', sicher: false), t(i * 11000)).stand,
    ];
    expect(staende.take(4), [ScanStand.pruefe, ScanStand.pruefe, ScanStand.pruefe, ScanStand.fertig]);
    expect(staende.skip(4).toSet(), {ScanStand.schonDa});
    expect(a.liegtNoch(t(11 * 11000 + 10000)), isTrue, reason: 'das naechste Bild ist noch nicht fertig');
    // Weggenommen: zwei Bilder ohne sie, dann ein zweites Exemplar
    leer(a, 2);
    expect(a.liegtNoch(t(14 * 11000)), isFalse);
    expect(a.gelesen(lesung('16-099', sicher: false), t(14 * 11000)).stand, ScanStand.pruefe);
  });

  group('Gleichnamige Karten (zwei verschiedene Cloud)', () {
    test('Liegt sie still und ist mal nur der Name lesbar, kommt sie nicht noch einmal dazu', () {
      for (final abstand in [400, 3000, 11000]) {
        final a = ScanAblauf(vieleAusgaben: true);
        var aufgenommen = 0;
        for (var i = 0; i < 60; i++) {
          // Zwei von drei Bildern ohne Nummer: Der Abgleich raet dann die andere Karte
          final r = i % 3 == 0 ? lesung('1-182', punkte: 8) : lesung('22-120', sicher: false);
          if (a.gelesen(r, t(i * abstand)).stand == ScanStand.fertig) aufgenommen++;
        }
        expect(aufgenommen, 1, reason: 'alle $abstand ms ein Bild');
      }
    });

    test('Eine Lesung mit Nummer gewinnt gegen das Raten am Namen, egal wann sie kommt', () {
      for (final stelle in [0, 1, 2, 3]) {
        final a = ScanAblauf(vieleAusgaben: true);
        late ({ScanStand stand, MatchResult treffer}) r;
        for (var i = 0; i < 4; i++) {
          r = a.gelesen(i == stelle ? lesung('1-182', punkte: 8) : lesung('22-120', sicher: false, punkte: 9), t(i * 400));
          expect(r.stand, i < 3 ? ScanStand.pruefe : ScanStand.fertig, reason: 'Nummer an Stelle $stelle, Bild $i');
        }
        expect(r.treffer.card.id, '1-182', reason: 'Nummer an Stelle $stelle');
      }
    });

    test('Beide mit Nummer gelesen: zwei Karten, die zweite geht sofort', () {
      final a = ScanAblauf(vieleAusgaben: true);
      a.gelesen(lesung('1-182', punkte: 8), t(0));
      expect(a.gelesen(lesung('1-182', punkte: 8), t(400)).stand, ScanStand.fertig);
      expect(a.gelesen(lesung('22-120', punkte: 8), t(1200)).stand, ScanStand.pruefe);
      final r = a.gelesen(lesung('22-120', punkte: 8), t(1600));
      expect((r.stand, r.treffer.card.id), (ScanStand.fertig, '22-120'));
    });

    test('Ohne Treffer, aber mit dem Namen der Karte: liegt noch da', () {
      final a = ScanAblauf(vieleAusgaben: true);
      a.gelesen(lesung('1-182', punkte: 8), t(0));
      a.gelesen(lesung('1-182', punkte: 8), t(400));
      for (var i = 1; i < 20; i++) {
        a.nichtsGelesen(name: 'Cloud', jetzt: t(400 + i * 500));
      }
      expect(a.liegtNoch(t(10000)), isTrue);
      for (var i = 0; i < 10; i++) {
        a.nichtsGelesen(name: 'Tifa', jetzt: t(10000 + i * 500));
      }
      expect(a.liegtNoch(t(15000)), isFalse);
      // Einmal weg, bringt der Name allein sie nicht zurueck
      a.nichtsGelesen(name: 'Cloud', jetzt: t(15100));
      expect(a.liegtNoch(t(15100)), isFalse);
    });
  });

  test('Nach einer Pause zaehlt nichts mehr zusammen', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    a.verwerfen();
    expect(a.pruefling(t(10)), isNull);
    expect(a.gelesen(lesung('FB01-010'), t(100)).stand, ScanStand.pruefe);
    // Aufgenommen, eine Minute Pause, dieselbe Karte noch einmal: ein zweites Exemplar
    expect(a.gelesen(lesung('FB01-010'), t(200)).stand, ScanStand.fertig);
    a.verwerfen();
    expect(a.gelesen(lesung('FB01-010'), t(60000)).stand, ScanStand.pruefe);
  });

  test('Bildvergleich uneins: eine Lesung mehr, die Mehrheit gewinnt', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-001-ALT', artwork: ArtworkPick.byImage), t(0));
    expect(a.gelesen(lesung('FB01-001', artwork: ArtworkPick.byImage), t(150)).stand, ScanStand.pruefe);
    final r = a.gelesen(lesung('FB01-001-ALT', artwork: ArtworkPick.byImage), t(300));
    expect((r.stand, r.treffer.card.id), (ScanStand.fertig, 'FB01-001-ALT'));
  });

  test('"Nicht zu entscheiden" ueberstimmt den Bildvergleich nicht', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-001-ALT', artwork: ArtworkPick.byImage), t(0));
    expect(a.gelesen(lesung('FB01-001'), t(150)).treffer.card.id, 'FB01-001-ALT');
  });
}
