import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Quellen, aus denen die App selbst eine Rangliste zeigt.
///
/// Andere Seiten (EGMAN, OPlayTCG, TCG Matchmaking) lassen keinen automatischen Abruf zu und
/// werden im Browser geoeffnet - siehe [metaSeiten].
enum MetaQuelle {
  /// Online-Turniere mit allen Partien: echte Siegquote.
  limitless('Limitless', 'Siegquote aus Online-Turnieren'),

  /// Turniere vor Ort, nur die guten Plaetze, dafuer mit Decklisten.
  topdecks('OnePieceTopDecks', 'Platzierungen aus Turnieren vor Ort');

  final String label;
  final String beschreibung;
  const MetaQuelle(this.label, this.beschreibung);
}

/// Seiten, die nur im Browser gehen. [url] bekommt das gerade gezeigte Set.
final metaSeiten = <({String name, String beschreibung, String Function(String set) url})>[
  (
    name: 'EGMAN · Turniere',
    beschreibung: 'Turniere und Decklisten des gewählten Sets',
    url: (set) => Uri.https('deckbuilder.egmanevents.com', '/optcg/tournaments', {'format': set}).toString(),
  ),
  (
    name: 'EGMAN · Meta',
    beschreibung: 'Leader-Übersicht von EGMAN Events',
    url: (_) => 'https://deckbuilder.egmanevents.com/optcg/meta',
  ),
  (
    name: 'OPlayTCG',
    beschreibung: 'Meta-Statistik auf Deutsch',
    url: (_) => 'https://oplaytcg.com/de/meta-stats',
  ),
  (
    name: 'TCG Matchmaking',
    beschreibung: 'Decklisten und Statistik',
    url: (_) => 'https://stats.tcgmatchmaking.com/decklist',
  ),
];

/// Bilanz eines Leaders gegen einen anderen.
typedef Duell = ({String gegner, int siege, int niederlagen});

/// Ein Leader in der Rangliste.
class MetaZeile {
  final String leader;

  /// Wie oft gespielt (Limitless) bzw. wie viele veroeffentlichte Decks (OnePieceTopDecks).
  final int anzahl;

  /// Anteil an allen gespielten Decks, 0 bis 1.
  final double anteil;

  /// Partien ohne Freilos und Spiegelduell. Bei OnePieceTopDecks unbekannt, also 0.
  final int siege;
  final int niederlagen;

  /// Platzierungspunkte, nur bei OnePieceTopDecks.
  final int punkte;
  final int turniersiege;
  final int top8;

  /// "S" bis "D", oder null: zu wenige Partien fuer einen Rang.
  final String? stufe;

  /// Haeufigste Gegner, haeufigster zuerst. Nur bei Limitless.
  final List<Duell> duelle;

  const MetaZeile({
    required this.leader,
    required this.anzahl,
    this.anteil = 0,
    this.siege = 0,
    this.niederlagen = 0,
    this.punkte = 0,
    this.turniersiege = 0,
    this.top8 = 0,
    this.stufe,
    this.duelle = const [],
  });

  int get partien => siege + niederlagen;

  /// Tatsaechliche Siegquote, 0 bis 1. Null ohne Partien.
  double? get siegquote => partien == 0 ? null : siege / partien;

  static MetaZeile? fromJson(Object? roh) {
    if (roh is! Map) return null;
    final leader = roh['l'];
    if (leader is! String || leader.isEmpty) return null;
    int ganz(String k) => roh[k] is num ? (roh[k] as num).toInt() : 0;
    return MetaZeile(
      leader: leader,
      anzahl: ganz('n'),
      anteil: roh['a'] is num ? (roh['a'] as num).toDouble() : 0,
      siege: ganz('s'),
      niederlagen: ganz('v'),
      punkte: ganz('p'),
      turniersiege: ganz('e'),
      top8: ganz('t'),
      stufe: roh['st'] is String ? roh['st'] as String : null,
      duelle: [
        if (roh['g'] is List)
          for (final d in roh['g'] as List)
            if (d is List && d.length >= 3 && d[0] is String && d[1] is num && d[2] is num)
              (gegner: d[0] as String, siege: (d[1] as num).toInt(), niederlagen: (d[2] as num).toInt()),
      ],
    );
  }

  static List<MetaZeile> liste(Object? roh) =>
      roh is List ? roh.map(MetaZeile.fromJson).whereType<MetaZeile>().toList() : const [];
}

/// Ein Online-Turnier mit den ersten acht Plaetzen.
class MetaTurnier {
  final String id;
  final String name;

  /// "2026-12-23"
  final String tag;
  final int spieler;
  final List<({int platz, String leader, int siege, int niederlagen})> spitze;

  const MetaTurnier({required this.id, required this.name, required this.tag, required this.spieler, required this.spitze});

  String get url => 'https://play.limitlesstcg.com/tournament/$id/standings';

  static MetaTurnier? fromJson(Object? roh) {
    if (roh is! Map || roh['id'] is! String || roh['n'] is! String) return null;
    return MetaTurnier(
      id: roh['id'] as String,
      name: roh['n'] as String,
      tag: '${roh['d'] ?? ''}',
      spieler: roh['z'] is num ? (roh['z'] as num).toInt() : 0,
      spitze: [
        if (roh['t'] is List)
          for (final p in roh['t'] as List)
            if (p is List && p.length >= 4 && p[0] is num && p[1] is String && p[2] is num && p[3] is num)
              (
                platz: (p[0] as num).toInt(),
                leader: p[1] as String,
                siege: (p[2] as num).toInt(),
                niederlagen: (p[3] as num).toInt(),
              ),
      ],
    );
  }
}

/// Rangliste der Leader eines Sets aus einer Quelle.
class MetaRangliste {
  final MetaQuelle quelle;
  final String set;

  /// 'en' oder 'jp', nur bei OnePieceTopDecks. Limitless-Turniere spielen das englische Format.
  final String? format;

  /// Zeitraum der ausgewerteten Turniere, "2026-11-16".
  final String von;
  final String bis;
  final int turniere;

  /// Spieler (Limitless) bzw. veroeffentlichte Decks (OnePieceTopDecks).
  final int teilnehmer;

  /// Beste zuerst; Leader ohne Rang am Ende.
  final List<MetaZeile> zeilen;

  /// Nur bei Limitless. Bei OnePieceTopDecks ergeben sich die Turniere aus den Decklisten.
  final List<MetaTurnier> turnierListe;

  MetaRangliste({
    required this.quelle,
    required this.set,
    this.format,
    this.von = '',
    this.bis = '',
    this.turniere = 0,
    this.teilnehmer = 0,
    required this.zeilen,
    this.turnierListe = const [],
  });

  /// Platz je Leader, 1 = bester. Leader ohne Stufe haben keinen.
  late final Map<String, int> rang = () {
    final ergebnis = <String, int>{};
    for (final z in zeilen) {
      if (z.stufe != null) ergebnis[z.leader] = ergebnis.length + 1;
    }
    return ergebnis;
  }();

  static MetaRangliste? ausLimitless(Object? roh) {
    if (roh is! Map || roh['set'] is! String) return null;
    final zeilen = MetaZeile.liste(roh['leader']);
    if (zeilen.isEmpty) return null;
    return MetaRangliste(
      quelle: MetaQuelle.limitless,
      set: roh['set'] as String,
      von: '${roh['von'] ?? ''}',
      bis: '${roh['bis'] ?? ''}',
      turniere: roh['turniere'] is num ? (roh['turniere'] as num).toInt() : 0,
      teilnehmer: roh['spieler'] is num ? (roh['spieler'] as num).toInt() : 0,
      zeilen: zeilen,
      turnierListe: [
        if (roh['liste'] is List)
          for (final t in roh['liste'] as List) ?MetaTurnier.fromJson(t),
      ],
    );
  }

  /// Aus decks.json, Schluessel "ranglisten".
  static MetaRangliste? ausTopdecks(Object? roh) {
    if (roh is! Map || roh['s'] is! String) return null;
    final zeilen = MetaZeile.liste(roh['r']);
    if (zeilen.isEmpty) return null;
    return MetaRangliste(
      quelle: MetaQuelle.topdecks,
      set: roh['s'] as String,
      format: roh['f'] == 'jp' ? 'jp' : 'en',
      von: '${roh['von'] ?? ''}',
      bis: '${roh['bis'] ?? ''}',
      turniere: roh['t'] is num ? (roh['t'] as num).toInt() : 0,
      teilnehmer: roh['n'] is num ? (roh['n'] as num).toInt() : 0,
      zeilen: zeilen,
    );
  }
}

/// Die Limitless-Auswertung (docs/data/meta.json, aus scripts/fetch-meta.js).
class MetaDaten {
  final String stand;

  /// Unter so vielen Partien bekommt ein Leader keinen Rang.
  final int minPartien;

  /// Leader-Namen aus der Quelle - fuer Leader, die der mitgelieferte Katalog noch nicht kennt.
  final Map<String, String> namen;

  /// Neuestes Set zuerst.
  final List<MetaRangliste> sets;

  const MetaDaten({required this.stand, required this.minPartien, required this.namen, required this.sets});

  static MetaDaten? parse(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is! Map || map['sets'] is! List) return null;
      final sets = (map['sets'] as List).map(MetaRangliste.ausLimitless).whereType<MetaRangliste>().toList();
      if (sets.isEmpty) return null;
      final namen = map['namen'];
      return MetaDaten(
        stand: '${map['stand'] ?? ''}',
        minPartien: map['minPartien'] is num ? (map['minPartien'] as num).toInt() : 30,
        namen: {
          if (namen is Map)
            for (final e in namen.entries)
              if (e.value is String) '${e.key}': e.value as String,
        },
        sets: sets,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Laedt die Limitless-Auswertung: mitgeliefert, zuletzt geladen oder frisch - wie VersionStore.
class MetaStore {
  static const remoteUrl = 'https://raw.githubusercontent.com/FeyzAras/onepiece-scanner/master/docs/data/meta.json';

  final String url;
  final Future<Directory> Function() _ordner;

  MetaStore({this.url = remoteUrl, Future<Directory> Function()? ordner})
      : _ordner = ordner ?? getApplicationSupportDirectory;

  Future<File> _datei() async => File('${(await _ordner()).path}${Platform.pathSeparator}meta.json');

  static Future<MetaDaten?> gebuendelt() async {
    try {
      return MetaDaten.parse(await rootBundle.loadString('assets/meta.json'));
    } catch (_) {
      return null;
    }
  }

  Future<MetaDaten?> gespeichert() async {
    try {
      final datei = await _datei();
      return await datei.exists() ? MetaDaten.parse(await datei.readAsString()) : null;
    } catch (_) {
      return null;
    }
  }

  /// Der juengere von zuletzt geladenem und mitgeliefertem Stand: Direkt nach einem App-Update
  /// ist der mitgelieferte oft neuer.
  Future<MetaDaten?> vorhanden() async {
    final alt = await gespeichert(), mit = await gebuendelt();
    if (alt == null || mit == null) return alt ?? mit;
    return mit.stand.compareTo(alt.stand) > 0 ? mit : alt;
  }

  /// Holt den aktuellen Stand und legt ihn ab. Null, wenn das nicht klappt.
  Future<MetaDaten?> abrufen() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final roh = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 30));
      final daten = MetaDaten.parse(roh);
      if (daten == null) return null;
      try {
        final datei = await _datei();
        await datei.parent.create(recursive: true);
        final zwischen = File('${datei.path}.tmp');
        await zwischen.writeAsString(roh, flush: true);
        await zwischen.rename(datei.path);
      } catch (_) {
        // Ohne Zwischenspeicher geht es trotzdem weiter
      }
      return daten;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
