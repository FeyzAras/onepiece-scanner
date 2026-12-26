import 'package:flutter_test/flutter_test.dart';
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

  test('Zwei Lesungen genuegen, eine nicht', () {
    final a = ScanAblauf(vieleAusgaben: false);
    expect(a.gelesen(lesung('FB01-010'), t(0)).stand, ScanStand.pruefe);
    expect(a.pruefling(t(100)), isNotNull);
    expect(a.gelesen(lesung('FB01-010'), t(150)).stand, ScanStand.fertig);
    expect(a.pruefling(t(160)), isNull);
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
    expect(a.gelesen(lesung('FB01-010'), t(4500)).stand, ScanStand.pruefe);
  });

  test('Nach einer Pause zaehlt nichts mehr zusammen', () {
    final a = ScanAblauf(vieleAusgaben: false);
    a.gelesen(lesung('FB01-010'), t(0));
    a.verwerfen();
    expect(a.pruefling(t(10)), isNull);
    expect(a.gelesen(lesung('FB01-010'), t(100)).stand, ScanStand.pruefe);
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
