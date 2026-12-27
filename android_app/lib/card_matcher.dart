import 'dart:convert';

import 'angaben.dart';
import 'card_model.dart';
import 'image_hash.dart';

/// Ergebnis eines Erkennungsversuchs.
///
/// Uebernommen wird eine Karte **nur**, wenn die aufgedruckte Kartennummer gelesen wurde
/// (z.B. OP07-055, unten rechts auf der Karte). Der Kartenname allein reicht nicht:
/// viele Karten heissen gleich, und Namen tauchen auch im Effekttext anderer Karten auf.
class MatchResult {
  final OpCard card;

  /// true, wenn zusaetzlich zur Nummer auch der Kartenname im gelesenen Text steht.
  final bool nameConfirmed;

  /// Alle Karten mit dieser Nummer (normales Artwork und Alt-Art). Mehr als ein
  /// Eintrag heisst: Es musste am Bild entschieden werden.
  final List<OpCard> variants;

  /// Wie sicher die Artwork-Entscheidung war.
  final ArtworkPick artwork;

  /// false, wenn nur die Spielkarte feststeht, nicht aber ihre Ausgabe - etwa bei Magic, wenn
  /// der Name gelesen wurde und die kleine Zeile unten nicht. Der Scanner sieht dann laenger
  /// hin, bevor er die wahrscheinlichste Ausgabe nimmt.
  final bool sicher;

  /// Je hoeher, desto mehr passt zusammen. Nur zum Vergleich zweier Treffer derselben Karte.
  final int punkte;

  /// Sprache der Karte, soweit sie zu lesen war - am aufgedruckten Kuerzel oder am Namen.
  final Sprache? sprache;

  /// false, wenn nur der englische Name dafuer spricht, siehe [Angaben.gelesen].
  final bool spracheSicher;

  const MatchResult(
    this.card,
    this.nameConfirmed,
    this.variants,
    this.artwork, {
    this.sicher = true,
    this.punkte = 0,
    this.sprache,
    this.spracheSicher = false,
  });

  MatchResult mitSprache(Sprache s, {required bool sicher}) => MatchResult(card, nameConfirmed, variants, artwork,
      sicher: this.sicher, punkte: punkte, sprache: s, spracheSicher: sicher);

  String get how => !sicher
      ? 'name'
      : nameConfirmed
          ? 'number+name'
          : 'number';
  bool get hasVariants => variants.length > 1;

  /// Was der Scanner mehrmals lesen muss: die Karte, nicht das Motiv oder die Ausgabe - die
  /// koennen von Bild zu Bild wechseln, ohne dass die Karte eine andere waere.
  String get schluessel => card.gruppe;
}

enum ArtworkPick {
  /// Nur ein Artwork zu dieser Nummer - nichts zu entscheiden.
  single,

  /// Mehrere Artworks, per Bildvergleich entschieden.
  byImage,

  /// Mehrere Artworks, aber kein brauchbarer Bildvergleich moeglich -
  /// es wurde die Standardversion genommen.
  fallback,
}

/// Was ein Erkennungsdurchlauf ergeben hat - auch der Fall "Name gelesen, Nummer nicht"
/// wird zurueckgemeldet, damit die App einen sinnvollen Hinweis anzeigen kann.
class MatchOutcome {
  final MatchResult? match;
  final String? nameOnlyHint;

  /// Fertiger Hinweis statt "… erkannt", z.B. bei einer Karte aus einem anderen Spiel.
  final String? hinweis;

  const MatchOutcome({this.match, this.nameOnlyHint, this.hinweis});

  bool get hasMatch => match != null;
}

const List<String> _knownPrefixes = ['OP', 'ST', 'EB', 'PRB', 'P'];

/// Ab diesem Abstand zwischen den beiden Artwork-Kandidaten gilt die Entscheidung
/// als belastbar. Darunter wird die Standardversion genommen.
const int kArtworkDecisionMargin = 4;

/// Bis zu diesem Abstand zeigen zwei Motive dasselbe Bild - etwa ein Nachdruck (_r1) und
/// die Normalversion. Zwischen solchen Zwillingen laesst sich am Bild nicht entscheiden;
/// sie zaehlen als ein Kandidat, und es gilt das Motiv mit dem kleinsten Platz.
const int kArtworkTwinBits = 4;

final RegExp _candidateRe = RegExp(r'\b([A-Za-z0-9]{1,5})\s*[-–—_.·]\s*(\d{3})\b');
final RegExp _headSplitRe = RegExp(r'^([A-Z0-9]*?)([0-9O]{0,2})$');

List<String> normalizeTokens(String text) => text
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
    .split(RegExp(r'\s+'))
    .where((t) => t.isNotEmpty)
    .toList();

bool _differsByOne(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) diff++;
  }
  return diff == 1;
}

List<String> _prefixCandidates(String letters) {
  final out = <String>{};
  if (_knownPrefixes.contains(letters)) out.add(letters);
  for (final known in _knownPrefixes) {
    if (_differsByOne(letters, known)) out.add(known);
  }
  if (out.isEmpty) out.add(letters);
  return out.toList();
}

class CardMatcher {
  final List<OpCard> cards;
  final Map<String, OpCard> _byId;
  final Map<String, List<OpCard>> _byBaseId;

  CardMatcher(this.cards)
      : _byId = {for (final c in cards) c.id.toUpperCase(): c},
        _byBaseId = _groupByBase(cards),
        _byProductId = _groupByProduct(cards);

  /// Der mitgelieferte Katalog (assets/cards.json). Zum Lesen neben der Oberflaeche, deshalb
  /// wird hier auch gleich aufbereitet, was sonst beim ersten Scan anfiele.
  static CardMatcher ausJson(String roh) =>
      CardMatcher([for (final j in jsonDecode(roh) as List) OpCard.fromJson(j as Map<String, dynamic>)])
        .._bestNameGuess(' ');

  /// Cardmarkets Produktnummer -> Karte. Nur eindeutige Zuordnungen.
  ///
  /// Bei Karten, zu denen es nur ein Cardmarket-Produkt gibt, tragen normales
  /// Artwork und Alt-Art dieselbe Produktnummer. Solche Faelle landen hier nicht,
  /// weil die Nummer dann nicht verraet, welche Variante gemeint ist.
  final Map<int, OpCard> _byProductId;

  static Map<int, OpCard> _groupByProduct(List<OpCard> cards) {
    final zaehler = <int, List<OpCard>>{};
    for (final c in cards) {
      final id = c.price?.idProduct;
      if (id != null) zaehler.putIfAbsent(id, () => []).add(c);
    }
    return {
      for (final e in zaehler.entries)
        if (e.value.length == 1) e.key: e.value.single,
    };
  }

  OpCard? byProductId(int idProduct) => _byProductId[idProduct];

  static Map<String, List<OpCard>> _groupByBase(List<OpCard> cards) {
    final map = <String, List<OpCard>>{};
    for (final c in cards) {
      map.putIfAbsent(c.baseId.toUpperCase(), () => []).add(c);
    }
    // Normalversion zuerst, dann -ALT, -ALT2 ... - feste Reihenfolge, die Rueckfall-
    // Entscheidung nimmt das erste Motiv
    for (final list in map.values) {
      list.sort((a, b) {
        final alt = (a.alt ? 1 : 0).compareTo(b.alt ? 1 : 0);
        return alt != 0 ? alt : a.motivIndex.compareTo(b.motivIndex);
      });
    }
    return map;
  }

  OpCard? byId(String id) => _byId[id.toUpperCase()];

  List<OpCard> variantsOf(OpCard card) => _byBaseId[card.baseId.toUpperCase()] ?? [card];

  /// Alle Ausgaben derselben Spielkarte. Bei One Piece traegt jede dieselbe Nummer - das sind
  /// also dieselben Karten wie [variantsOf].
  List<OpCard> ausgabenVon(OpCard card) => variantsOf(card);

  /// [cameraHash] ist der Bild-Fingerabdruck des aktuellen Kamerabildes. Er entscheidet,
  /// welches Artwork gemeint ist, wenn es zu einer Nummer mehrere gibt.
  MatchOutcome match(String ocrText, {String? cameraHash}) {
    final tokens = normalizeTokens(ocrText);
    final joined = tokens.join(' ');

    final baseId = _findNumber(ocrText);
    if (baseId != null) {
      final variants = _byBaseId[baseId] ?? const [];
      if (variants.isNotEmpty) {
        final picked = _pickVariant(variants, cameraHash);
        final nameTokens = normalizeTokens(picked.card.name);
        final nameJoined = nameTokens.join(' ');
        final nameConfirmed = nameJoined.length > 2 && joined.contains(nameJoined);
        return MatchOutcome(
          match: MatchResult(picked.card, nameConfirmed, variants, picked.pick),
        );
      }
    }

    return MatchOutcome(nameOnlyHint: _bestNameGuess(joined));
  }

  /// Waehlt das Motiv am Bild. Seit v0.14 sind alle Motive Kandidaten - auch SP-Karten
  /// und Nachdrucke -ALT2, -ALT3 ... (vorher nur Normalversion und -ALT).
  ///
  /// Messung mit simuliertem Kamerarauschen (10 von 64 Bit gekippt, alle 3.293 Motive mit
  /// Fingerabdruck): weitere Motive zu 94 % richtig (vorher nie), Normalversion und -ALT
  /// 97,8 % statt 98,4 %. Ein falsches Motiv wird praktisch nie gewaehlt - wer unsicher ist,
  /// faellt auf die Normalversion zurueck. Siehe ENTWICKLUNG.md, "Artwork-Unterscheidung".
  ({OpCard card, ArtworkPick pick}) _pickVariant(List<OpCard> variants, String? cameraHash) {
    if (variants.length == 1) return (card: variants.first, pick: ArtworkPick.single);

    if (cameraHash != null) {
      final scored = <({OpCard card, int distance})>[];
      for (final v in variants) {
        final h = v.imgHash;
        if (h != null) scored.add((card: v, distance: ImageHash.distance(cameraHash, h)));
      }
      if (scored.length >= 2) {
        scored.sort((a, b) {
          final d = a.distance.compareTo(b.distance);
          return d != 0 ? d : a.card.motivIndex.compareTo(b.card.motivIndex);
        });
        final bester = scored.first;
        bool zwilling(OpCard c) => ImageHash.distance(c.imgHash!, bester.card.imgHash!) <= kArtworkTwinBits;
        // Unter bildgleichen Zwillingen das Motiv mit dem kleinsten Platz (Normal vor Nachdruck)
        final wahl = scored
            .where((s) => zwilling(s.card))
            .map((s) => s.card)
            .reduce((a, b) => b.motivIndex < a.motivIndex ? b : a);
        final naechstesAnderes = scored.where((s) => !zwilling(s.card)).firstOrNull;
        // Nur Zwillinge (Normalversion und Nachdruck mit demselben Bild): nichts zu entscheiden
        if (naechstesAnderes == null) return (card: wahl, pick: ArtworkPick.fallback);
        if (naechstesAnderes.distance - bester.distance >= kArtworkDecisionMargin) {
          return (card: wahl, pick: ArtworkPick.byImage);
        }
      }
    }
    return (card: variants.first, pick: ArtworkPick.fallback);
  }

  /// Sucht in beliebigem Text eine Kartennummer und gibt die Basis-ID zurueck.
  ///
  /// Bewusst oeffentlich: Der Import braucht genau dieselbe Toleranz wie die
  /// Texterkennung - `OPO1-OO1`, `op01 001`, `OP1-1`. Eine zweite Zahlenlogik
  /// daneben waere eine zweite Wahrheit, die irgendwann auseinanderlaeuft.
  ///
  /// Entscheidend: Akzeptiert wird nur, was einer **real existierenden** Karten-ID
  /// entspricht. Dadurch sind Falschtreffer praktisch ausgeschlossen.
  String? findNumber(String text) => _findNumber(text);

  String? _findNumber(String text) {
    for (final m in _candidateRe.allMatches(text)) {
      final rawHead = m.group(1)!.toUpperCase();
      final tail = m.group(2)!;
      final parts = _headSplitRe.firstMatch(rawHead);
      final letters = (parts?.group(1) ?? rawHead).replaceAll('0', 'O').replaceAll('1', 'I');
      final digits = (parts?.group(2) ?? '').replaceAll('O', '0');

      for (final prefix in _prefixCandidates(letters)) {
        final ids = <String>[
          if (digits.isNotEmpty) '$prefix${digits.padLeft(2, '0')}-$tail',
          '$prefix-$tail',
        ];
        for (final id in ids) {
          if (_byBaseId.containsKey(id)) return id;
        }
      }
    }
    return null;
  }

  /// Jeder Name einmal, so normalisiert wie der gelesene Text. Ohne diesen Merker wurden bei
  /// jedem Bild ohne Nummer alle Namen neu zerlegt.
  late final Map<String, String> _namen = () {
    final m = <String, String>{};
    for (final name in {for (final c in cards) c.name}) {
      final n = normalizeTokens(name).join(' ');
      if (n.length > 4) m.putIfAbsent(n, () => name);
    }
    return m;
  }();

  String? _bestNameGuess(String joined) {
    if (joined.isEmpty) return null;
    for (final e in _namen.entries) {
      if (joined.contains(e.key)) return e.value;
    }
    return null;
  }
}
