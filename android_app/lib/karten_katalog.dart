import 'card_model.dart';
import 'druck_karte.dart';
import 'karten_suche.dart';
import 'spiel.dart';

/// Sortierung im Reiter "Karten" - angelehnt an Cardmarkets Kartenliste.
enum KatalogSortierung { nummer, preisAuf, preisAb, nameAuf, nameAb, seltenheit }

extension KatalogSortierungLabel on KatalogSortierung {
  String get label => switch (this) {
        KatalogSortierung.nummer => 'Nummer',
        KatalogSortierung.preisAuf => 'Preis aufsteigend',
        KatalogSortierung.preisAb => 'Preis absteigend',
        KatalogSortierung.nameAuf => 'Name A–Z',
        KatalogSortierung.nameAb => 'Name Z–A',
        KatalogSortierung.seltenheit => 'Seltenheit, seltenste zuerst',
      };

  /// Kurzform fuer den Knopf.
  String get kurz => switch (this) {
        KatalogSortierung.nummer => 'Nummer',
        KatalogSortierung.preisAuf => 'Preis ↑',
        KatalogSortierung.preisAb => 'Preis ↓',
        KatalogSortierung.nameAuf => 'Name A–Z',
        KatalogSortierung.nameAb => 'Name Z–A',
        KatalogSortierung.seltenheit => 'Seltenheit',
      };
}

/// Welche Motive: alle, nur die Normalversion, oder nur Parallelen, SP und Nachdrucke.
enum MotivFilter { alle, normal, alternativ }

extension MotivFilterLabel on MotivFilter {
  String get label => switch (this) {
        MotivFilter.alle => 'Alle',
        MotivFilter.normal => 'Nur Normal',
        MotivFilter.alternativ => 'Parallelen & SP',
      };

  /// Bei Magic, Pokémon und Lorcana gibt es keine Parallelen, dafuer viele Ausgaben je Karte.
  String labelFuer(Spiel spiel) => !spiel.vieleAusgaben
      ? (this == MotivFilter.alternativ && !spiel.istOnePiece ? 'Nur Parallelen' : label)
      : switch (this) {
          MotivFilter.alle => 'Alle Ausgaben',
          _ => 'Jede Karte einmal',
        };

  static List<MotivFilter> fuer(Spiel spiel) =>
      spiel.vieleAusgaben ? const [MotivFilter.alle, MotivFilter.normal] : MotivFilter.values;
}

enum BesitzFilter { alle, besessen, fehlend }

extension BesitzFilterLabel on BesitzFilter {
  String get label => switch (this) {
        BesitzFilter.alle => 'Alle',
        BesitzFilter.besessen => 'Habe ich',
        BesitzFilter.fehlend => 'Fehlt mir',
      };
}

/// Alles, wonach im Reiter "Karten" eingegrenzt werden kann. Unveraenderlich - jede
/// Aenderung ist ein neues Objekt, damit die Ansicht einfach vergleichen kann.
class KatalogFilter {
  /// Freitext wie in der Kartensuche ("op18", "newgate sp").
  final String suche;

  /// Set-Code. Dazu zaehlen auch Motive anderer Nummern, die im Produkt des Sets
  /// stecken - wie bei Cardmarket, wo die SP-Karten im OP-18-Display unter OP18 stehen.
  final String? set;

  final Set<String> seltenheiten;

  /// Farben wie im Katalog: Red, Green, Blue, Purple, Black, Yellow.
  final Set<String> farben;

  /// Kartentypen wie im Katalog: LEADER, CHARACTER, EVENT, STAGE.
  final Set<String> typen;

  final MotivFilter motive;
  final BesitzFilter besitz;

  /// Preisspanne in Euro, beide Grenzen eingeschlossen. Null = offen.
  final double? preisVon;
  final double? preisBis;

  const KatalogFilter({
    this.suche = '',
    this.set,
    this.seltenheiten = const {},
    this.farben = const {},
    this.typen = const {},
    this.motive = MotivFilter.alle,
    this.besitz = BesitzFilter.alle,
    this.preisVon,
    this.preisBis,
  });

  /// Wie viele Filter ausser Suche und Set gesetzt sind - fuer die Zahl am Filter-Knopf.
  int get anzahlFilter =>
      (seltenheiten.isNotEmpty ? 1 : 0) +
      (farben.isNotEmpty ? 1 : 0) +
      (typen.isNotEmpty ? 1 : 0) +
      (motive != MotivFilter.alle ? 1 : 0) +
      (besitz != BesitzFilter.alle ? 1 : 0) +
      (preisVon != null || preisBis != null ? 1 : 0);

  bool get leer => suche.trim().isEmpty && set == null && anzahlFilter == 0;

  KatalogFilter mit({
    String? suche,
    String? set,
    bool setLoeschen = false,
    Set<String>? seltenheiten,
    Set<String>? farben,
    Set<String>? typen,
    MotivFilter? motive,
    BesitzFilter? besitz,
    double? preisVon,
    double? preisBis,
    bool preisLoeschen = false,
  }) =>
      KatalogFilter(
        suche: suche ?? this.suche,
        set: setLoeschen ? null : (set ?? this.set),
        seltenheiten: seltenheiten ?? this.seltenheiten,
        farben: farben ?? this.farben,
        typen: typen ?? this.typen,
        motive: motive ?? this.motive,
        besitz: besitz ?? this.besitz,
        preisVon: preisLoeschen ? null : (preisVon ?? this.preisVon),
        preisBis: preisLoeschen ? null : (preisBis ?? this.preisBis),
      );

  /// Alle Filter weg, Suche und Set bleiben.
  KatalogFilter ohneFilter() => KatalogFilter(suche: suche, set: set);
}

class KartenKatalog {
  /// Gehoert ein Motiv zum Set? Eigene Nummer oder Produkt des Sets.
  static bool imSet(OpCard k, String code) => k.setCode == code || k.produktSets.contains(code);

  /// Seltenste zuerst. Promos ans Ende - ihre Seltenheit sagt nichts ueber den Wert.
  static const _seltenheitsRang = {
    'TR': 0,
    'SP CARD': 1,
    'SEC': 2,
    'SR': 3,
    'L': 4,
    'R': 5,
    'UC': 6,
    'C': 7,
    'P': 8,
  };

  static int seltenheitsRang(String rarity) => _seltenheitsRang[rarity.toUpperCase()] ?? 9;

  /// Platz der Karte nach Seltenheit in ihrem Spiel, seltenste zuerst.
  static int rang(OpCard k) =>
      k.spiel.istOnePiece ? seltenheitsRang(k.rarity) : k.spiel.seltenheitsRang(k.rarity);

  /// Reihenfolge der Set-Gruppen: Booster, Extra-Booster, Starter, Premium, Promos.
  static const _gruppen = ['OP', 'EB', 'ST', 'PRB', 'P'];

  /// Sortierschluessel eines Set-Codes: Gruppe, dann Nummer ("OP05" -> (0, 5)).
  static (int, int) setSchluessel(String code) {
    final m = RegExp(r'^([A-Z]+)(\d*)$').firstMatch(code.toUpperCase());
    if (m == null) return (_gruppen.length, 0);
    final gruppe = _gruppen.indexOf(m.group(1)!);
    return (gruppe < 0 ? _gruppen.length : gruppe, int.tryParse(m.group(2)!) ?? 0);
  }

  static int _setVergleich(String a, String b) {
    final x = setSchluessel(a), y = setSchluessel(b);
    final g = x.$1.compareTo(y.$1);
    if (g != 0) return g;
    final n = x.$2.compareTo(y.$2);
    return n != 0 ? n : a.compareTo(b);
  }

  /// Nummernfolge wie im Sammelalbum: Set, Kartennummer, Motiv.
  static int nummernVergleich(OpCard a, OpCard b) {
    if (a.ordnung >= 0 && b.ordnung >= 0) {
      final o = a.ordnung.compareTo(b.ordnung);
      return o != 0 ? o : a.motivIndex.compareTo(b.motivIndex);
    }
    final s = _setVergleich(a.setCode, b.setCode);
    if (s != 0) return s;
    final n = a.baseId.compareTo(b.baseId);
    return n != 0 ? n : a.motivIndex.compareTo(b.motivIndex);
  }

  /// Set-Codes des Katalogs, neueste zuerst innerhalb jeder Gruppe (OP18, OP17 ... EB05 ...).
  /// Die Kataloge der anderen Spiele sind schon sortiert.
  static List<String> setCodes(Iterable<OpCard> katalog) {
    final codes = katalog.map((k) => k.setCode).toSet().toList();
    if (katalog.isNotEmpty && katalog.first.ordnung >= 0) return codes;
    codes.sort((a, b) {
      final x = setSchluessel(a), y = setSchluessel(b);
      final g = x.$1.compareTo(y.$1);
      return g != 0 ? g : y.$2.compareTo(x.$2);
    });
    return codes;
  }

  /// Wendet Filter und Sortierung an.
  ///
  /// Karten ohne Preis stehen bei der Preissortierung in beiden Richtungen am Ende - wie
  /// bei Cardmarket, wo Artikel ohne Angebot nach hinten rutschen. Mit einer Preisspanne
  /// fallen sie heraus, sie haben ja keinen Preis in der Spanne.
  ///
  /// [sucht] prueft die Suchanfrage - fuer die grossen Kataloge [SpielKatalog.pruefer].
  static List<OpCard> anwenden(
    List<OpCard> katalog,
    KatalogFilter f,
    KatalogSortierung sortierung, {
    required double Function(OpCard card) preisVon,
    required int Function(OpCard card) besitzVon,
    bool Function(OpCard card)? sucht,
  }) {
    final passtZurSuche = sucht ?? (OpCard k) => KartenSuche.passt(k, f.suche);
    final jeKarteEinmal =
        f.motive == MotivFilter.normal && katalog.isNotEmpty && katalog.first.spiel.vieleAusgaben ? <SpielKarte>{} : null;
    final preise = <OpCard, double>{};
    double preis(OpCard k) => preise[k] ??= preisVon(k);

    final treffer = <OpCard>[];
    for (final k in katalog) {
      if (f.set != null && !imSet(k, f.set!)) continue;
      if (f.seltenheiten.isNotEmpty && !f.seltenheiten.contains(k.rarity)) continue;
      if (f.farben.isNotEmpty &&
          !(k.colors.isEmpty ? f.farben.contains(Spiel.farblos) : k.colors.any(f.farben.contains))) {
        continue;
      }
      if (f.typen.isNotEmpty && !f.typen.contains(k.cardType.toUpperCase())) continue;
      if (jeKarteEinmal == null && f.motive == MotivFilter.normal && k.alt) continue;
      if (f.motive == MotivFilter.alternativ && !k.alt) continue;
      if (f.besitz != BesitzFilter.alle) {
        final hat = besitzVon(k) > 0;
        if (f.besitz == BesitzFilter.besessen && !hat) continue;
        if (f.besitz == BesitzFilter.fehlend && hat) continue;
      }
      if (f.preisVon != null || f.preisBis != null) {
        final p = preis(k);
        if (p <= 0) continue;
        // Auf den Cent genau vergleichen - 0,10 soll 0,10 € einschliessen
        final cent = (p * 100).round();
        if (f.preisVon != null && cent < (f.preisVon! * 100).round()) continue;
        if (f.preisBis != null && cent > (f.preisBis! * 100).round()) continue;
      }
      if (!passtZurSuche(k)) continue;
      // Der Katalog beginnt mit dem neuesten Set - die erste Ausgabe ist die neueste
      if (jeKarteEinmal != null && k is DruckKarte && !jeKarteEinmal.add(k.karte)) continue;
      treffer.add(k);
    }

    int nachPreis(OpCard a, OpCard b, {required bool auf}) {
      final pa = preis(a), pb = preis(b);
      if ((pa > 0) != (pb > 0)) return pa > 0 ? -1 : 1;
      final c = auf ? pa.compareTo(pb) : pb.compareTo(pa);
      return c != 0 ? c : nummernVergleich(a, b);
    }

    // Einmal je Karte statt zweimal je Vergleich - bei 100.000 Karten der Unterschied zwischen
    // sofort und sekundenlang
    final namen = <OpCard, String>{};
    String name(OpCard k) => namen[k] ??= k.name.toLowerCase();

    /// Bei gleichem Namen bleibt es in beiden Richtungen bei der Nummernfolge.
    int nachName(OpCard a, OpCard b, {bool auf = true}) {
      final c = auf ? name(a).compareTo(name(b)) : name(b).compareTo(name(a));
      return c != 0 ? c : nummernVergleich(a, b);
    }

    final raenge = <String, int>{};
    int rang(OpCard k) => raenge[k.rarity] ??= KartenKatalog.rang(k);

    switch (sortierung) {
      case KatalogSortierung.nummer:
        // Die Kataloge der anderen Spiele stehen schon in dieser Reihenfolge
        if (treffer.isNotEmpty && treffer.first.ordnung < 0) treffer.sort(nummernVergleich);
      case KatalogSortierung.preisAuf:
        treffer.sort((a, b) => nachPreis(a, b, auf: true));
      case KatalogSortierung.preisAb:
        treffer.sort((a, b) => nachPreis(a, b, auf: false));
      case KatalogSortierung.nameAuf:
        treffer.sort(nachName);
      case KatalogSortierung.nameAb:
        treffer.sort((a, b) => nachName(a, b, auf: false));
      case KatalogSortierung.seltenheit:
        treffer.sort((a, b) {
          final r = rang(a).compareTo(rang(b));
          if (r != 0) return r;
          // Gleiche Seltenheit: Parallelen vor Normalversionen, dann die teurere zuerst
          if (a.alt != b.alt) return a.alt ? -1 : 1;
          return nachPreis(a, b, auf: false);
        });
    }
    return treffer;
  }

  /// Seltenheiten in der gewohnten Reihenfolge (C, UC, R, SR, SEC, L, SP, TR, P), nur die
  /// im Katalog vorkommenden; unbekannte hinten.
  static List<String> seltenheiten(Iterable<OpCard> katalog) {
    if (katalog.isEmpty) return const [];
    final folge = katalog.first.spiel.seltenheiten.keys.toList();
    final vorhanden = katalog.map((k) => k.rarity).where((r) => r.isNotEmpty).toSet().toList();
    int platz(String r) {
      final i = folge.indexOf(r);
      return i < 0 ? folge.length : i;
    }

    vorhanden.sort((a, b) {
      final r = platz(a).compareTo(platz(b));
      return r != 0 ? r : a.compareTo(b);
    });
    return vorhanden;
  }
}
