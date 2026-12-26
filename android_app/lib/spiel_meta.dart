import 'dart:convert';

/// Eine Karte in einer Turnierliste. [karte] ist eine Karten-ID (Pokémon, Lorcana) oder ein
/// Name (Magic) - die Quellen nennen mal das eine, mal das andere.
typedef ListenKarte = ({int anzahl, String karte});

List<ListenKarte> _liste(Object? j) => [
      if (j is List)
        for (final e in j)
          if (e is List && e.length > 1 && e[0] is num && (e[0] as num) > 0) (anzahl: (e[0] as num).toInt(), karte: '${e[1]}'),
    ];

double? _zahl(Object? x) => x is num ? x.toDouble() : null;
int _ganz(Object? x) => x is num ? x.toInt() : 0;
String _text(Object? x) => x is String ? x : '';

/// Nur https-Adressen weitergeben - was hier steht, oeffnet die App im Browser.
String? _url(Object? x) => x is String && x.startsWith('https://') ? x : null;

/// Wie eine Rangliste zustande kommt.
enum MetaArt {
  /// Anteil an den vorn platzierten Turnierdecks. Eine Siegquote gibt es nicht.
  anteil,

  /// Siegquote je Commander aus privaten Runden.
  commander,

  /// Siegquote aus allen Partien der Turniere.
  quote,
}

/// Eine Zeile der Rangliste: ein Decktyp oder ein Commander.
class MetaZeile {
  final int rang;

  /// Schluessel der Decklisten, oder null.
  final String? listen;
  final String name;

  /// S bis D. Null = zu wenige Partien fuer einen Rang.
  final String? stufe;
  final double? anteil;
  final double? quote;
  final int siege;
  final int niederlagen;
  final int unentschieden;
  final int turniersiege;

  /// Wie oft gespielt.
  final int anzahl;
  final int? elo;
  final int? spieler;

  /// Art des Decks: Aggro, Control, Combo.
  final String? gruppe;
  final List<({String gegner, int siege, int niederlagen})> duelle;
  final String? url;

  const MetaZeile({
    required this.rang,
    this.listen,
    required this.name,
    this.stufe,
    this.anteil,
    this.quote,
    this.siege = 0,
    this.niederlagen = 0,
    this.unentschieden = 0,
    this.turniersiege = 0,
    this.anzahl = 0,
    this.elo,
    this.spieler,
    this.gruppe,
    this.duelle = const [],
    this.url,
  });

  int get partien => siege + niederlagen;

  static MetaZeile? ausJson(Object? j, int rang) {
    if (j is! Map || _text(j['n']).isEmpty) return null;
    final g = j['g'];
    return MetaZeile(
      rang: rang,
      listen: j['r'] is String ? j['r'] as String : null,
      name: _text(j['n']),
      stufe: j['st'] is String ? j['st'] as String : null,
      anteil: _zahl(j['a']),
      quote: _zahl(j['w']),
      siege: _ganz(j['s']),
      niederlagen: _ganz(j['v']),
      unentschieden: _ganz(j['e']),
      turniersiege: _ganz(j['t']),
      anzahl: _ganz(j['z']),
      elo: j['el'] is num ? _ganz(j['el']) : null,
      spieler: j['pi'] is num ? _ganz(j['pi']) : null,
      gruppe: g is String ? g : null,
      duelle: [
        if (g is List)
          for (final d in g)
            if (d is List && d.length > 2) (gegner: '${d[0]}', siege: _ganz(d[1]), niederlagen: _ganz(d[2])),
      ],
      url: _url(j['u']),
    );
  }
}

/// Rangliste eines Spielformats aus einer Quelle fuer einen Zeitraum.
class MetaTabelle {
  final String formatId;
  final String formatName;
  final String quelle;
  final MetaArt art;
  final String zeitId;
  final String zeitName;

  /// Erster und letzter Tag der Daten, ISO. [von] kann fehlen.
  final String von;
  final String bis;
  final int turniere;

  /// Zahl der Decks bzw. Partien hinter der Rangliste.
  final int zahl;

  /// Durchschnittliche Siegquote, wenn sie nicht bei 50 % liegt (Commander).
  final double? mittel;
  final int minPartien;

  /// Die Decktypen heissen nach ihrem Commander.
  final bool kommandeur;
  final String? url;
  final List<MetaZeile> zeilen;

  const MetaTabelle({
    required this.formatId,
    required this.formatName,
    required this.quelle,
    required this.art,
    required this.zeitId,
    required this.zeitName,
    this.von = '',
    this.bis = '',
    this.turniere = 0,
    this.zahl = 0,
    this.mittel,
    this.minPartien = 0,
    this.kommandeur = false,
    this.url,
    required this.zeilen,
  });

  /// Tage seit dem letzten Ergebnis, oder null.
  int? alter(DateTime jetzt) {
    final tag = DateTime.tryParse(bis);
    return tag == null ? null : jetzt.difference(tag).inDays;
  }

  static MetaTabelle? ausJson(Object? j) {
    if (j is! Map) return null;
    final art = MetaArt.values.where((a) => a.name == j['art']).firstOrNull;
    final liste = j['liste'];
    if (art == null || liste is! List) return null;
    final zeilen = <MetaZeile>[];
    var rang = 0;
    for (final z in liste) {
      final zeile = MetaZeile.ausJson(z, z is Map && z['st'] != null ? rang + 1 : 0);
      if (zeile == null) continue;
      if (zeile.rang > 0) rang = zeile.rang;
      zeilen.add(zeile);
    }
    if (zeilen.isEmpty) return null;
    return MetaTabelle(
      formatId: _text(j['id']),
      formatName: _text(j['name']),
      quelle: _text(j['quelle']),
      art: art,
      zeitId: _text(j['zeit']),
      zeitName: _text(j['zeitName']),
      von: _text(j['von']),
      bis: _text(j['bis']),
      turniere: _ganz(j['turniere']),
      zahl: _ganz(j['zahl']),
      mittel: _zahl(j['mittel']),
      minPartien: _ganz(j['minPartien']),
      kommandeur: j['kommandeur'] == true,
      url: _url(j['url']),
      zeilen: zeilen,
    );
  }
}

/// Eine veroeffentlichte Deckliste.
class TurnierDeck {
  final String turnier;
  final String platz;
  final String datum;
  final int spieler;
  final String? url;
  final List<ListenKarte> karten;
  final List<ListenKarte> seite;
  final List<String> kommandeure;

  const TurnierDeck({
    required this.turnier,
    this.platz = '',
    this.datum = '',
    this.spieler = 0,
    this.url,
    required this.karten,
    this.seite = const [],
    this.kommandeure = const [],
  });

  static TurnierDeck? ausJson(Object? j) {
    if (j is! Map) return null;
    final karten = _liste(j['l']);
    if (karten.isEmpty) return null;
    return TurnierDeck(
      turnier: _text(j['t']),
      platz: '${j['p'] ?? ''}',
      datum: _text(j['d']),
      spieler: _ganz(j['z']),
      url: _url(j['u']),
      karten: karten,
      seite: _liste(j['sb']),
      kommandeure: [if (j['k'] is List) for (final k in j['k'] as List) '$k'],
    );
  }
}

/// Woher Ranglisten stammen, mit Adresse und Lizenz fuer die Nennung.
typedef MetaHerkunft = ({String id, String name, String? url, String? lizenz});

/// Alle Ranglisten und Decklisten eines Spiels.
class SpielMeta {
  final String stand;
  final List<MetaHerkunft> quellen;
  final List<MetaTabelle> tabellen;
  final Map<String, List<TurnierDeck>> decks;

  const SpielMeta({required this.stand, this.quellen = const [], this.tabellen = const [], this.decks = const {}});

  MetaHerkunft? herkunft(String id) => quellen.where((q) => q.id == id).firstOrNull;

  /// Formate in der Reihenfolge der Datei, jedes einmal.
  List<({String id, String name})> get formate {
    final schon = <String>{};
    return [
      for (final t in tabellen)
        if (schon.add(t.formatId)) (id: t.formatId, name: t.formatName),
    ];
  }

  /// Zeitraeume eines Formats.
  List<MetaTabelle> zuFormat(String formatId) => tabellen.where((t) => t.formatId == formatId).toList();

  /// Null nur, wenn die Datei unbrauchbar ist. Ohne Ranglisten ist sie gueltig - fuer Fusion
  /// World gibt es keine freie Quelle.
  static SpielMeta? parse(String roh) {
    try {
      final j = jsonDecode(roh);
      if (j is! Map) return null;
      final decks = <String, List<TurnierDeck>>{};
      final rohDecks = j['decks'];
      if (rohDecks is Map) {
        rohDecks.forEach((k, v) {
          final liste = [if (v is List) for (final d in v) ?TurnierDeck.ausJson(d)];
          if (liste.isNotEmpty) decks['$k'] = liste;
        });
      }
      return SpielMeta(
        stand: _text(j['stand']),
        quellen: [
          if (j['quellen'] is List)
            for (final q in j['quellen'] as List)
              if (q is Map)
                (id: _text(q['id']), name: _text(q['name']), url: _url(q['url']), lizenz: q['lizenz'] is String ? q['lizenz'] as String : null),
        ],
        tabellen: [if (j['formate'] is List) for (final f in j['formate'] as List) ?MetaTabelle.ausJson(f)],
        decks: decks,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Ein fertig gekauftes Deck (Magic).
class Precon {
  final String name;
  final String set;
  final String datum;

  /// Art: Commander, Starter, Challenger, Planeswalker, Duel Deck ...
  final String art;
  final List<String> kommandeure;
  final List<ListenKarte> karten;
  final List<ListenKarte> seite;

  const Precon({
    required this.name,
    required this.set,
    required this.datum,
    required this.art,
    this.kommandeure = const [],
    required this.karten,
    this.seite = const [],
  });

  int get anzahl => karten.fold(0, (s, k) => s + k.anzahl) + kommandeure.length;

  static List<Precon>? parseAll(String roh) {
    try {
      final j = jsonDecode(roh);
      final decks = j is Map ? j['decks'] : null;
      if (decks is! List) return null;
      final liste = <Precon>[];
      for (final d in decks) {
        if (d is! Map) continue;
        final karten = _liste(d['l']);
        if (karten.isEmpty) continue;
        liste.add(Precon(
          name: _text(d['n']),
          set: _text(d['s']),
          datum: _text(d['d']),
          art: _text(d['a']),
          kommandeure: [if (d['k'] is List) for (final k in d['k'] as List) '$k'],
          karten: karten,
          seite: _liste(d['sb']),
        ));
      }
      return liste.isEmpty ? null : liste;
    } catch (_) {
      return null;
    }
  }
}
