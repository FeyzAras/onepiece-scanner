import 'package:flutter/foundation.dart';

import 'druck_karte.dart' show falte;

/// Wie eine Partie ausging. [code] steht im gespeicherten Datensatz und aendert sich nie.
enum Ergebnis {
  sieg('s', 'Gewonnen'),
  niederlage('n', 'Verloren'),
  unentschieden('u', 'Unentschieden');

  final String code;
  final String wort;
  const Ergebnis(this.code, this.wort);

  static Ergebnis? finde(Object? code) => values.where((e) => e.code == code).firstOrNull;
}

/// Eine gespielte Partie mit einem eigenen Deck.
///
/// Der Gegner ist freier Text. Kein Katalog kennt jedes Deck, das einem gegenuebersitzt, und
/// "blauer Kontrolldeck-Typ" ist eine brauchbare Angabe.
@immutable
class Partie {
  /// Wann eingetragen, zugleich die Kennung im Deck.
  final DateTime am;

  /// Decks der Gegner. Mehrere nur in Commander-Runden, leer = nicht angegeben.
  final List<String> gegner;
  final Ergebnis ergebnis;
  final String notiz;

  const Partie({required this.am, this.gegner = const [], required this.ergebnis, this.notiz = ''});

  /// Auf Millisekunden genau, so wie es gespeichert wird - sonst waere dieselbe Partie nach dem
  /// naechsten Start eine andere.
  static DateTime jetzt() => DateTime.fromMillisecondsSinceEpoch(DateTime.now().millisecondsSinceEpoch);

  Map<String, dynamic> toJson() => {
        'at': am.millisecondsSinceEpoch,
        'e': ergebnis.code,
        if (gegner.isNotEmpty) 'g': gegner,
        if (notiz.isNotEmpty) 't': notiz,
      };

  static Partie? fromJson(Object? j) {
    if (j is! Map) return null;
    final am = j['at'], ergebnis = Ergebnis.finde(j['e']), g = j['g'];
    if (am is! num || ergebnis == null) return null;
    return Partie(
      am: DateTime.fromMillisecondsSinceEpoch(am.toInt()),
      gegner: [
        if (g is List)
          for (final x in g)
            if (x is String && x.trim().isNotEmpty) x.trim(),
      ],
      ergebnis: ergebnis,
      notiz: j['t'] is String ? j['t'] as String : '',
    );
  }
}

/// Siege und Niederlagen gezaehlt.
///
/// Unentschieden gehen nicht in die Siegquote ein - genauso rechnen die Ranglisten der App, sonst
/// liesse sich die eigene Quote nicht mit ihnen vergleichen.
class Bilanz {
  final int siege;
  final int niederlagen;
  final int unentschieden;

  const Bilanz({this.siege = 0, this.niederlagen = 0, this.unentschieden = 0});

  factory Bilanz.von(Iterable<Partie> partien) {
    var s = 0, n = 0, u = 0;
    for (final p in partien) {
      switch (p.ergebnis) {
        case Ergebnis.sieg:
          s++;
        case Ergebnis.niederlage:
          n++;
        case Ergebnis.unentschieden:
          u++;
      }
    }
    return Bilanz(siege: s, niederlagen: n, unentschieden: u);
  }

  int get partien => siege + niederlagen + unentschieden;

  /// 0 bis 1, null ohne entschiedene Partie.
  double? get quote => siege + niederlagen == 0 ? null : siege / (siege + niederlagen);

  /// "3 Siege · 1 Niederlage · 1 Unentschieden".
  String get text => [
        siege == 1 ? '1 Sieg' : '$siege Siege',
        niederlagen == 1 ? '1 Niederlage' : '$niederlagen Niederlagen',
        if (unentschieden > 0) '$unentschieden Unentschieden',
      ].join(' · ');
}

/// Bilanz je Gegner-Deck, meistgespielte zuerst. Gross- und Kleinschreibung, Punkte und Akzente
/// trennen nicht; angezeigt wird die zuletzt benutzte Schreibweise.
///
/// Eine Commander-Runde zaehlt fuer jeden der Gegner am Tisch.
List<({String name, Bilanz bilanz})> bilanzJeGegner(List<Partie> partien) {
  final je = <String, List<Partie>>{};
  final namen = <String, String>{};
  for (final p in [...partien]..sort((a, b) => b.am.compareTo(a.am))) {
    for (final MapEntry(:key, :value) in {for (final g in p.gegner.reversed) _schluessel(g): g}.entries) {
      (je[key] ??= []).add(p);
      namen[key] ??= value;
    }
  }
  return [for (final e in je.entries) (name: namen[e.key]!, bilanz: Bilanz.von(e.value))]..sort((a, b) {
      final c = b.bilanz.partien.compareTo(a.bilanz.partien);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
}

/// Namen aus reinen Sonderzeichen oder fremder Schrift falten zu nichts - dann zaehlt der Text.
String _schluessel(String name) {
  final f = falte(name);
  return f.isEmpty ? name.trim() : f;
}

/// Vorschlaege beim Eintragen: zuerst Gegner von frueher, haeufigste zuerst, dann [weitere].
/// Ohne Doppelte, ohne das, was schon dasteht.
List<String> gegnerVorschlaege({
  required String text,
  required List<Partie> frueher,
  required Iterable<String> weitere,
  Iterable<String> ohne = const [],
  int max = 6,
}) {
  final woerter = falte(text).split(' ').where((w) => w.isNotEmpty).toList();
  bool passt(String name) {
    final n = falte(name);
    return woerter.every(n.contains);
  }

  final schon = {_schluessel(text), for (final o in ohne) _schluessel(o)};
  final aus = <String>[];
  for (final name in [for (final g in bilanzJeGegner(frueher)) if (passt(g.name)) g.name].followedBy(weitere)) {
    if (aus.length >= max) break;
    if (schon.add(_schluessel(name))) aus.add(name);
  }
  return aus;
}
