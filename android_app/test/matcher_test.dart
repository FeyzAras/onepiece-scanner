import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:onepiece_scanner/card_matcher.dart';
import 'package:onepiece_scanner/card_model.dart';
import 'package:onepiece_scanner/image_hash.dart';

/// Prueft die Erkennungslogik gegen den echten Kartenkatalog - ohne Geraet,
/// laeuft direkt auf dem Rechner (`flutter test`).
void main() {
  late CardMatcher matcher;

  setUpAll(() {
    final raw = File('assets/cards.json').readAsStringSync();
    final cards = (jsonDecode(raw) as List).cast<Map<String, dynamic>>().map(OpCard.fromJson).toList();
    matcher = CardMatcher(cards);
  });

  group('Kartennummer erkennen', () {
    test('Katalog ist geladen', () {
      expect(matcher.cards.length, greaterThan(3000));
    });

    test('sauber gelesene Nummer trifft exakt', () {
      final r = matcher.match('Roronoa Zoro OP01-001 LEADER');
      expect(r.hasMatch, isTrue);
      expect(r.match!.card.id, 'OP01-001');
      expect(r.match!.nameConfirmed, isTrue, reason: 'Name steht auch im Text');
      expect(r.match!.how, 'number+name');
    });

    test('Punkt statt Bindestrich wird toleriert', () {
      expect(matcher.match('blah OP01.001 blah').match?.card.id, 'OP01-001');
    });

    test('typischer OCR-Fehler (P als O gelesen) wird korrigiert', () {
      final r = matcher.match('Supernovas/Straw Hat Crew oo01.001 um');
      expect(r.match?.card.id, 'OP01-001');
    });

    test('Starter-Deck-Nummer wird erkannt', () {
      expect(matcher.match('ST01-013 Roronoa Zoro').match?.card.id, 'ST01-013');
    });

    test('Nummer ohne Namen im Text gilt trotzdem, aber ohne Namensbestaetigung', () {
      final r = matcher.match('irgendein text OP01-001 noch mehr text');
      expect(r.match?.card.id, 'OP01-001');
      expect(r.match?.nameConfirmed, isFalse);
      expect(r.match?.how, 'number');
    });
  });

  group('Ohne Kartennummer wird nichts uebernommen', () {
    // Das war der Fehler in der ersten Fassung: Beim Scannen von "Snake Dance"
    // wurden reihum Gina, Portgas.D.Ace usw. erkannt, weil deren Namen im
    // Effekttext der Karte vorkommen.
    test('Kartenname allein ergibt keinen Treffer', () {
      final r = matcher.match('LEADER Roronoa Zoro Supernovas Straw Hat Crew');
      expect(r.hasMatch, isFalse, reason: 'ohne Nummer darf nichts uebernommen werden');
      expect(r.nameOnlyHint, 'Roronoa Zoro', reason: 'als Hinweis fuer den Nutzer aber gemeldet');
    });

    test('fremder Name im Effekttext loest keinen Treffer aus', () {
      final r = matcher.match('Snake Dance Gib deinem Leader Portgas.D.Ace und Gina Kraft');
      expect(r.hasMatch, isFalse);
    });

    test('wirrer Text liefert weder Treffer noch Hinweis', () {
      final r = matcher.match('zzz qqq wirrer text ohne alles');
      expect(r.hasMatch, isFalse);
      expect(r.nameOnlyHint, isNull);
    });

    test('echter OCR-Rohtext mit lesbarer Nummer wird erkannt', () {
      const realOcr = '''
mm 5000 %
ar " ofiyour; Characters gain caf
- LEADER [A :
Roronoa Zoro rll
Supernovas/Straw Hat Crew oo01.001 um''';
      expect(matcher.match(realOcr).match?.card.id, 'OP01-001');
    });
  });

  group('Artwork am Bild unterscheiden', () {
    // Zu sehr vielen Nummern gibt es zwei Karten: normales Artwork und Alt-Art.
    // Nummer und Name sind identisch - nur das Bild entscheidet.
    test('Testkarte hat zwei Artworks mit verschiedenen Fingerabdruecken', () {
      final normal = matcher.byId('OP01-001')!;
      final alt = matcher.byId('OP01-001-ALT')!;
      expect(normal.imgHash, isNotNull);
      expect(alt.imgHash, isNotNull);
      expect(normal.imgHash, isNot(alt.imgHash));
    });

    test('ohne Bildvergleich wird die Standardversion genommen', () {
      final r = matcher.match('Roronoa Zoro OP01-001').match!;
      expect(r.card.id, 'OP01-001');
      expect(r.card.alt, isFalse);
      expect(r.artwork, ArtworkPick.fallback, reason: 'mehrere Artworks, aber nichts zum Vergleichen');
      expect(r.hasVariants, isTrue);
    });

    test('passender Bild-Fingerabdruck waehlt die Alt-Art', () {
      final alt = matcher.byId('OP01-001-ALT')!;
      final r = matcher.match('Roronoa Zoro OP01-001', cameraHash: alt.imgHash).match!;
      expect(r.card.id, 'OP01-001-ALT');
      expect(r.artwork, ArtworkPick.byImage);
    });

    test('passender Bild-Fingerabdruck waehlt die Normalversion', () {
      final normal = matcher.byId('OP01-001')!;
      final r = matcher.match('Roronoa Zoro OP01-001', cameraHash: normal.imgHash).match!;
      expect(r.card.id, 'OP01-001');
      expect(r.artwork, ArtworkPick.byImage);
    });

    test('bei eindeutiger Nummer gibt es nichts zu entscheiden', () {
      // Karte ohne zweites Artwork suchen
      final solo = matcher.cards.firstWhere((c) => matcher.variantsOf(c).length == 1);
      final r = matcher.match(solo.baseId).match!;
      expect(r.artwork, ArtworkPick.single);
      expect(r.hasVariants, isFalse);
    });

    // Gleiches Bild: dasselbe Motiv oder ein bildgleicher Zwilling (Nachdruck)
    bool gleichesBild(OpCard gewaehlt, OpCard ziel) =>
        gewaehlt.id == ziel.id || ImageHash.distance(gewaehlt.imgHash!, ziel.imgHash!) <= kArtworkTwinBits;

    test('Artwork-Entscheidung funktioniert fuer viele Karten, nicht nur die Testkarte', () {
      var correct = 0;
      var tested = 0;
      for (final card in matcher.cards.where((c) => c.alt && c.imgHash != null).take(300)) {
        final r = matcher.match(card.baseId, cameraHash: card.imgHash).match;
        if (r == null) continue;
        tested++;
        if (gleichesBild(r.card, card)) correct++;
      }
      expect(tested, greaterThan(250));
      expect(correct / tested, greaterThan(0.95),
          reason: 'bei passendem Fingerabdruck muss fast immer das richtige Artwork gewaehlt werden');
    });

    test('SP-Karte aus einem spaeteren Set wird am Bild erkannt (OP17-040 aus OP-18)', () {
      final sp = matcher.byId('OP17-040-ALT2');
      expect(sp, isNotNull, reason: 'Katalog kennt das SP-Motiv');
      expect(sp!.rarity, contains('SP'));
      expect(sp.imgHash, isNotNull);
      final r = matcher.match('Edward.Newgate OP17-040', cameraHash: sp.imgHash).match!;
      expect(r.card.id, 'OP17-040-ALT2');
      expect(r.artwork, ArtworkPick.byImage);
    });

    test('Nachdruck mit gleichem Bild: die Normalversion, nicht geraten', () {
      // Bildgleiche Zwillinge lassen sich nicht am Bild trennen; die Ausgabe waehlt man dann
      // in den Kartendetails
      final zwillinge = matcher.cards.where((c) => c.istNachdruck && c.imgHash != null).toList();
      expect(zwillinge, isNotEmpty);
      var geprueft = 0;
      for (final r1 in zwillinge.take(100)) {
        final normal = matcher.byId(r1.baseId);
        if (normal?.imgHash == null || ImageHash.distance(normal!.imgHash!, r1.imgHash!) > kArtworkTwinBits) continue;
        final r = matcher.match(r1.baseId, cameraHash: r1.imgHash).match!;
        expect(r.card.motivIndex, lessThanOrEqualTo(r1.motivIndex), reason: r1.id);
        geprueft++;
      }
      expect(geprueft, greaterThan(10));
    });
  });

  // Die Messung, mit der v0.14 alle Motive zum Bildvergleich zugelassen hat: Kamerarauschen
  // als zufaellig gekippte Bits, fester Zufall fuer wiederholbare Ergebnisse. Damals:
  // weitere Motive 94 %, Normal und -ALT 97,8 %, falsches Motiv praktisch nie.
  group('Bildvergleich mit Kamerarauschen (alle Motive)', () {
    var seed = 12345;
    double zufall() => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
    String rauschen(String hex, int bits) {
      final stellen = <int>{};
      while (stellen.length < bits) {
        stellen.add((zufall() * 64).floor());
      }
      final ziffern = hex.split('').map((z) => int.parse(z, radix: 16)).toList();
      for (final s in stellen) {
        ziffern[s ~/ 4] ^= 1 << (3 - s % 4);
      }
      return ziffern.map((z) => z.toRadixString(16)).join();
    }

    test('10 Bit Rauschen: weitere Motive ueber 90 %, Normal/-ALT ueber 96 %, kaum Fehlgriffe', () {
      final proNummer = <String, List<OpCard>>{};
      for (final c in matcher.cards.where((c) => c.imgHash != null && !c.jpOnly)) {
        proNummer.putIfAbsent(c.baseId, () => []).add(c);
      }
      var altOk = 0, altN = 0, neuOk = 0, neuN = 0, fehlgriffe = 0;
      for (final gruppe in proNummer.values.where((g) => g.length > 1)) {
        for (final ziel in gruppe) {
          for (var t = 0; t < 3; t++) {
            final r = matcher.match(ziel.baseId, cameraHash: rauschen(ziel.imgHash!, 10)).match!;
            final ok = r.card.imgHash != null &&
                (r.card.id == ziel.id || ImageHash.distance(r.card.imgHash!, ziel.imgHash!) <= kArtworkTwinBits);
            if (ziel.motivIndex <= 1) {
              altN++;
              if (ok) altOk++;
            } else {
              neuN++;
              if (ok) neuOk++;
            }
            if (!ok && r.artwork == ArtworkPick.byImage) fehlgriffe++;
          }
        }
      }
      expect(neuN, greaterThan(1000));
      expect(altOk / altN, greaterThan(0.96), reason: 'Normal/-ALT: $altOk von $altN');
      expect(neuOk / neuN, greaterThan(0.90), reason: 'weitere Motive: $neuOk von $neuN');
      expect(fehlgriffe / (altN + neuN), lessThan(0.002), reason: '$fehlgriffe falsche Motive');
    });
  });

  group('Cardmarket-Preise', () {
    test('Beispielkarte hat echten Preis', () {
      final card = matcher.byId('OP01-001')!;
      expect(card.price, isNotNull);
      expect(card.price!.amount, greaterThan(0));
      expect(card.price!.currency, 'EUR');
      expect(card.price!.source, 'cardmarket');
      expect(card.price!.asOf, isNotEmpty);
    });

    test('fast alle Karten haben einen Preis', () {
      // Normalversionen praktisch alle. Seit v0.13 kennt der Katalog jedes Motiv - auch
      // Turnier- und Sammelmotive, zu denen Cardmarket keine erkennbare Version fuehrt.
      // Die bleiben ohne geratenen Preis; der Nutzer waehlt dort die Version selbst.
      final normal = matcher.cards.where((c) => !c.alt && !c.jpOnly).toList();
      final normalMitPreis = normal.where((c) => c.price != null).length;
      expect(normalMitPreis / normal.length, greaterThan(0.97));
      final withPrice = matcher.cards.where((c) => c.price != null).length;
      expect(withPrice / matcher.cards.length, greaterThan(0.9));
    });
  });

  group('Preis trifft die richtige Druckvariante', () {
    // Cardmarket fuehrt pro Kartennummer mehrere Produkte. Vorher bekamen normales
    // Artwork und Alt-Art denselben (zu niedrigen) Preis - das war der Kernfehler.
    test('Alt-Art kostet mehr als die Normalversion, wenn sie teurer ist', () {
      final normal = matcher.byId('OP01-001')!;
      final alt = matcher.byId('OP01-001-ALT')!;
      expect(normal.price!.amount, lessThan(alt.price!.amount));
      // Bewusst kein fester Betrag: Die Preise im Katalog werden mit jeder Version
      // aufgefrischt, ein Tagespreis (frueher 1,87 EUR) liess den Test sonst scheitern.
      // Gepruefte Regel: Die Alt-Art ist ein Sammlerdruck, die Normalversion nicht -
      // genau das ging frueher verloren, als beide denselben Preis bekamen.
      expect(normal.price!.amount, lessThan(20), reason: 'Normalversion ist ein gewoehnlicher Druck');
      expect(alt.price!.amount, greaterThan(normal.price!.amount * 10),
          reason: 'Alt-Art liegt um ein Vielfaches darueber');
    });

    test('beide Varianten kennen die Spanne aller Cardmarket-Versionen', () {
      final alt = matcher.byId('OP01-001-ALT')!;
      expect(alt.hasPriceChoice, isTrue);
      expect(alt.priceOptions.length, greaterThan(2));
      // aufsteigend sortiert
      for (var i = 1; i < alt.priceOptions.length; i++) {
        expect(alt.priceOptions[i], greaterThanOrEqualTo(alt.priceOptions[i - 1]));
      }
      expect(alt.priceOptions, contains(alt.price!.amount));
    });

    test('der zugeordnete Preis steht immer in der Optionsliste', () {
      var checked = 0;
      for (final card in matcher.cards.where((c) => c.hasPriceChoice && c.price != null).take(400)) {
        expect(card.priceOptions.any((o) => (o - card.price!.amount).abs() < 0.005), isTrue,
            reason: '${card.id}: ${card.price!.amount} fehlt in ${card.priceOptions}');
        checked++;
      }
      expect(checked, greaterThan(300));
    });

    test('Zuordnungssicherheit ist gesetzt und bei den meisten Karten gut', () {
      final withPrice = matcher.cards.where((c) => c.price != null).toList();
      final sicher = withPrice
          .where((c) => c.price!.confidence != PriceConfidence.unsicher)
          .length;
      expect(sicher / withPrice.length, greaterThan(0.8),
          reason: 'mindestens 80 % sollten eindeutig oder als Paar zugeordnet sein');
    });

    test('bei Karten mit nur einer Version gibt es nichts zu waehlen', () {
      final einfach = matcher.cards.firstWhere((c) => c.price != null && !c.hasPriceChoice);
      expect(einfach.priceOptions, isEmpty);
    });
  });
}
