import 'card_model.dart';
import 'deck_model.dart';
import 'meta_model.dart';

/// Ordnen und Eingrenzen der Meta - reine Logik, ohne Oberflaeche.
enum MetaSortierung {
  rangliste('Rangliste – beste zuerst', 'Rangliste'),
  vorhanden('Karten vorhanden, dann Rangliste', 'Vorhanden'),
  gespielt('Am meisten gespielt', 'Gespielt'),
  turniersiege('Turniersiege', 'Turniersiege'),
  leader('Leader A–Z', 'Leader A–Z'),
  neueste('Neueste zuerst', 'Neueste');

  final String label;
  final String kurz;
  const MetaSortierung(this.label, this.kurz);

  static const fuerLeader = [rangliste, vorhanden, gespielt, turniersiege, leader];
  static const fuerDecks = [rangliste, vorhanden, neueste, leader];
}

/// Wie viel eines Decks in der Sammlung liegt, in groben Stufen.
///
/// "Karten vorhanden, dann Rangliste" braucht Stufen: Nach dem genauen Prozentwert sortiert
/// haette fast jedes Deck seinen eigenen Platz, und die Rangliste kaeme nie zum Zug.
enum BesitzStufe {
  komplett('Komplett vorhanden', 1),
  viel('Mindestens 80 % vorhanden', 0.8),
  halb('Mindestens die Hälfte vorhanden', 0.5),
  wenig('Mindestens ein Viertel vorhanden', 0.25),
  kaum('Weniger als ein Viertel vorhanden', 0),
  unbekannt('Keine Deckliste bekannt', -1);

  final String label;
  final double ab;
  const BesitzStufe(this.label, this.ab);

  static BesitzStufe fuer(DeckCoverage? c) {
    if (c == null || c.needed == 0) return unbekannt;
    if (c.missing <= 0) return komplett;
    return values.firstWhere((s) => s != komplett && c.ratio >= s.ab);
  }
}

/// Filter "Meine Karten".
enum MetaBesitz {
  alle('Alle'),
  halb('Mindestens die Hälfte'),
  komplett('Komplett');

  final String label;
  const MetaBesitz(this.label);

  bool passt(DeckCoverage? c) => switch (this) {
        alle => true,
        halb => c != null && c.ratio >= 0.5,
        komplett => c != null && c.needed > 0 && c.missing <= 0,
      };
}

class MetaFilter {
  final Set<String> farben;
  final String? leader;
  final MetaBesitz besitz;
  final String suche;

  const MetaFilter({this.farben = const {}, this.leader, this.besitz = MetaBesitz.alle, this.suche = ''});

  MetaFilter mit({Set<String>? farben, String? leader, bool leaderLoeschen = false, MetaBesitz? besitz, String? suche}) =>
      MetaFilter(
        farben: farben ?? this.farben,
        leader: leaderLoeschen ? null : (leader ?? this.leader),
        besitz: besitz ?? this.besitz,
        suche: suche ?? this.suche,
      );

  /// Filter hinter dem Knopf "Filter" - Leader und Suche haben ihr eigenes Feld.
  int get anzahl => farben.length + (besitz == MetaBesitz.alle ? 0 : 1);
  bool get leer => anzahl == 0 && leader == null && suche.isEmpty;

  /// Leader und Farbe. Ein Leader mit unbekannten Farben faellt bei einem Farbfilter heraus.
  bool leaderPasst(String? id, OpCard? karte) {
    if (leader != null && id != leader) return false;
    return farben.isEmpty || (karte != null && karte.colors.any(farben.contains));
  }

  bool _enthaelt(Iterable<String?> texte) {
    if (suche.isEmpty) return true;
    final q = suche.toLowerCase();
    return texte.any((t) => t != null && t.toLowerCase().contains(q));
  }
}

/// Ein Leader der Rangliste mit dem, was die Sammlung dazu hergibt.
class LeaderZeile {
  final MetaZeile meta;

  /// Platz in der Rangliste der Quelle, null ohne Rang.
  final int? rang;

  /// Stelle in der Rangliste, auch fuer Leader ohne Rang.
  final int stelle;
  final OpCard? karte;
  final String name;

  /// Decklisten dieses Leaders, beste Platzierung zuerst.
  final List<Deck> decks;

  /// Die Liste, von der am meisten in der Sammlung liegt. Null ohne Deckliste.
  final DeckCoverage? beste;

  /// Aus welchem Set die Listen stammen, wenn nicht aus dem gezeigten.
  final String? decksAusSet;

  const LeaderZeile({
    required this.meta,
    required this.rang,
    required this.stelle,
    required this.karte,
    required this.name,
    this.decks = const [],
    this.beste,
    this.decksAusSet,
  });
}

/// Beste Platzierung zuerst, bei gleichen Punkten das neuere Deck.
int nachPunkten(Deck a, Deck b) {
  final p = b.punkte.compareTo(a.punkte);
  return p != 0 ? p : b.tag.compareTo(a.tag);
}

/// Verbindet die Rangliste mit Katalog, Decklisten und Sammlung.
///
/// Decklisten kommen immer aus [decks] (OnePieceTopDecks); Limitless veroeffentlicht zu
/// diesen Turnieren keine. Gibt es zum Leader keine Liste aus dem gezeigten Set, gelten die
/// aus dem neuesten Set, in dem er vorkommt - mit [LeaderZeile.decksAusSet] kenntlich.
List<LeaderZeile> leaderZeilen(
  MetaRangliste r, {
  required List<Deck> decks,
  required int Function(String baseId) besitz,
  required OpCard? Function(String baseId) karteVon,
  Map<String, String> namen = const {},
}) {
  bool formatPasst(Deck d) => r.format == null || d.format == r.format;
  final gefragt = {for (final z in r.zeilen) z.leader};
  final imSet = <String, List<Deck>>{};
  final sonst = <String, List<Deck>>{};
  for (final d in decks) {
    final l = d.leaderId;
    if (l == null || !gefragt.contains(l) || !formatPasst(d)) continue;
    (d.set == r.set ? imSet : sonst).putIfAbsent(l, () => []).add(d);
  }

  return [
    for (final (i, z) in r.zeilen.indexed)
      () {
        var liste = imSet[z.leader] ?? const <Deck>[];
        String? ausSet;
        if (liste.isEmpty) {
          final andere = [...?sonst[z.leader]]..sort((a, b) => b.tag.compareTo(a.tag));
          if (andere.isNotEmpty) {
            ausSet = andere.first.set;
            liste = andere.where((d) => d.set == ausSet).toList();
          }
        }
        DeckCoverage? beste;
        for (final d in liste) {
          final c = DeckCoverage.von(d, besitz);
          if (beste == null || c.ratio > beste.ratio) beste = c;
        }
        final karte = karteVon(z.leader);
        return LeaderZeile(
          meta: z,
          rang: r.rang[z.leader],
          stelle: i,
          karte: karte,
          name: karte?.name ?? namen[z.leader] ?? z.leader,
          decks: [...liste]..sort(nachPunkten),
          beste: beste,
          decksAusSet: ausSet,
        );
      }(),
  ];
}

/// Leader eingrenzen und ordnen.
List<LeaderZeile> leaderOrdnen(List<LeaderZeile> zeilen, MetaFilter filter, MetaSortierung sortierung) {
  final liste = zeilen
      .where((z) =>
          filter.leaderPasst(z.meta.leader, z.karte) &&
          filter.besitz.passt(z.beste) &&
          filter._enthaelt([z.name, z.meta.leader, ...z.decks.map((d) => d.name)]))
      .toList();
  int nach(LeaderZeile a, LeaderZeile b) => switch (sortierung) {
        MetaSortierung.rangliste || MetaSortierung.neueste => 0,
        MetaSortierung.vorhanden => BesitzStufe.fuer(a.beste).index.compareTo(BesitzStufe.fuer(b.beste).index),
        MetaSortierung.gespielt => b.meta.anzahl.compareTo(a.meta.anzahl),
        MetaSortierung.turniersiege => b.meta.turniersiege.compareTo(a.meta.turniersiege),
        MetaSortierung.leader => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      };
  // Gleichstand entscheidet immer die Rangliste
  return liste
    ..sort((a, b) {
      final c = nach(a, b);
      return c != 0 ? c : a.stelle.compareTo(b.stelle);
    });
}

/// Ein Deck mit seinem Leader-Rang und der Abdeckung durch die Sammlung.
typedef DeckZeile = ({Deck deck, DeckCoverage besitz, int? rang, int stelle, String leaderName});

/// Decks eines Sets eingrenzen und ordnen. [zeilen] liefert Rang und Namen der Leader.
List<DeckZeile> decksOrdnen(
  Iterable<Deck> decks,
  List<LeaderZeile> zeilen,
  MetaFilter filter,
  MetaSortierung sortierung, {
  required int Function(String baseId) besitz,
  required OpCard? Function(String baseId) karteVon,
}) {
  final jeLeader = {for (final z in zeilen) z.meta.leader: z};
  final liste = <DeckZeile>[];
  for (final d in decks) {
    final id = d.leaderId;
    final z = jeLeader[id];
    final karte = z?.karte ?? (id == null ? null : karteVon(id));
    final name = z?.name ?? karte?.name ?? id ?? d.name;
    if (!filter.leaderPasst(id, karte)) continue;
    if (!filter._enthaelt([d.name, name, id, d.player, d.tournament, d.host])) continue;
    final c = DeckCoverage.von(d, besitz);
    if (!filter.besitz.passt(c)) continue;
    // Leader ausserhalb der Rangliste hinter alle anderen
    liste.add((deck: d, besitz: c, rang: z?.rang, stelle: z?.stelle ?? zeilen.length, leaderName: name));
  }

  int stelle(DeckZeile a, DeckZeile b) {
    final s = a.stelle.compareTo(b.stelle);
    return s != 0 ? s : (a.deck.leaderId ?? '').compareTo(b.deck.leaderId ?? '');
  }

  int nach(DeckZeile a, DeckZeile b) {
    switch (sortierung) {
      case MetaSortierung.vorhanden:
        final s = BesitzStufe.fuer(a.besitz).index.compareTo(BesitzStufe.fuer(b.besitz).index);
        if (s != 0) return s;
        final l = stelle(a, b);
        return l != 0 ? l : b.besitz.ratio.compareTo(a.besitz.ratio);
      case MetaSortierung.neueste:
        final t = b.deck.tag.compareTo(a.deck.tag);
        return t != 0 ? t : b.deck.punkte.compareTo(a.deck.punkte);
      case MetaSortierung.leader:
        final n = a.leaderName.toLowerCase().compareTo(b.leaderName.toLowerCase());
        return n != 0 ? n : stelle(a, b);
      case MetaSortierung.rangliste:
      case MetaSortierung.gespielt:
      case MetaSortierung.turniersiege:
        return stelle(a, b);
    }
  }

  return liste
    ..sort((a, b) {
      final c = nach(a, b);
      return c != 0 ? c : nachPunkten(a.deck, b.deck);
    });
}

/// Ein Turnier vor Ort, zusammengesetzt aus seinen veroeffentlichten Decks.
class TurnierVorOrt {
  final String name;
  final String? veranstalter;
  final String tag;
  final String? region;

  /// Beste Platzierung zuerst.
  final List<Deck> decks;

  const TurnierVorOrt({required this.name, this.veranstalter, required this.tag, this.region, required this.decks});
}

/// Fasst Decks nach Turnier zusammen, neuestes zuerst.
List<TurnierVorOrt> turniereAus(Iterable<Deck> decks) {
  final je = <String, List<Deck>>{};
  for (final d in decks) {
    je.putIfAbsent('${d.date}|${d.tournament}|${d.host}', () => []).add(d);
  }
  return [
    for (final g in je.values)
      TurnierVorOrt(
        name: (g.first.tournament ?? '').isEmpty ? 'Turnier' : g.first.tournament!,
        veranstalter: g.first.host,
        tag: g.first.tag,
        region: g.first.region,
        decks: g..sort(nachPunkten),
      ),
  ]..sort((a, b) {
      final t = b.tag.compareTo(a.tag);
      return t != 0 ? t : nachPunkten(a.decks.first, b.decks.first);
    });
}

List<TurnierVorOrt> turniereFiltern(List<TurnierVorOrt> liste, MetaFilter f, OpCard? Function(String) karteVon) => liste
    .where((t) =>
        t.decks.any((d) => f.leaderPasst(d.leaderId, d.leaderId == null ? null : karteVon(d.leaderId!))) &&
        f._enthaelt([t.name, t.veranstalter, t.region, ...t.decks.map((d) => d.player)]))
    .toList();

List<MetaTurnier> onlineTurniereFiltern(List<MetaTurnier> liste, MetaFilter f, OpCard? Function(String) karteVon) => liste
    .where((t) => t.spitze.any((p) => f.leaderPasst(p.leader, karteVon(p.leader))) && f._enthaelt([t.name]))
    .toList();

/// "2026-12-23" -> "23.12.2026", mit [kurz] "23.12.". Unlesbares bleibt, wie es ist.
String tagAnzeige(String tag, {bool kurz = false}) {
  final t = tag.split('-');
  if (t.length != 3) return tag;
  return '${t[2]}.${t[1]}.${kurz ? '' : t[0]}';
}

/// 0,556 -> "55,6 %"
String prozent(double wert, {int stellen = 1}) => '${(wert * 100).toStringAsFixed(stellen).replaceAll('.', ',')} %';
