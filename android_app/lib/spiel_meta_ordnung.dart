import 'deck_model.dart';
import 'druck_karte.dart';
import 'meta_ordnung.dart';
import 'spiel_decks.dart';
import 'spiel_meta.dart';

/// Ordnen und Eingrenzen der Ranglisten von Magic, Pokémon und Lorcana - ohne Oberflaeche.
enum SpielMetaSortierung {
  rangliste('Rangliste – beste zuerst', 'Rangliste'),
  vorhanden('Karten vorhanden, dann Rangliste', 'Vorhanden'),
  quote('Höchste Siegquote', 'Siegquote'),
  gespielt('Am meisten gespielt', 'Gespielt'),
  name('Name A–Z', 'Name A–Z');

  final String label;
  final String kurz;
  const SpielMetaSortierung(this.label, this.kurz);

  /// Ohne Partien gibt es keine Siegquote - dann ist die Rangliste schon die Haeufigkeit.
  static List<SpielMetaSortierung> fuer(MetaArt art) =>
      art == MetaArt.anteil ? const [rangliste, vorhanden, name] : values;
}

class SpielMetaFilter {
  /// Farbidentitaet des Commanders: Er muss alle gewaehlten Farben haben.
  final Set<String> farben;
  final MetaBesitz besitz;

  /// AGGRO, CONTROL oder COMBO.
  final String? gruppe;

  /// Commander mit weniger Partien ausblenden.
  final int minPartien;
  final String suche;

  const SpielMetaFilter({
    this.farben = const {},
    this.besitz = MetaBesitz.alle,
    this.gruppe,
    this.minPartien = standardPartien,
    this.suche = '',
  });

  /// Unter 500 Partien stehen oben lauter Commander, die kaum jemand spielt.
  static const standardPartien = 500;
  static const partienStufen = [100, 500, 2000, 10000];

  SpielMetaFilter mit({
    Set<String>? farben,
    MetaBesitz? besitz,
    String? Function()? gruppe,
    int? minPartien,
    String? suche,
  }) =>
      SpielMetaFilter(
        farben: farben ?? this.farben,
        besitz: besitz ?? this.besitz,
        gruppe: gruppe == null ? this.gruppe : gruppe(),
        minPartien: minPartien ?? this.minPartien,
        suche: suche ?? this.suche,
      );

  /// Einstellungen hinter dem Knopf "Filter".
  int get anzahl => farben.length + (besitz == MetaBesitz.alle ? 0 : 1) + (gruppe == null ? 0 : 1);
}

/// Eine Zeile der Rangliste mit Bild und Decklisten.
class SpielMetaZeile {
  final MetaZeile meta;

  /// Platz unter den gezeigten Zeilen mit Rang, null ohne Rang.
  final int? rang;

  /// Der Commander, wenn die Tabelle nach Commandern geht.
  final DruckKarte? kommandeur;

  /// Bild fuer die Zeile: Commander oder eine Karte, nach der das Deck heisst.
  final DruckKarte? bild;
  final List<TurnierDeck> decks;

  const SpielMetaZeile({required this.meta, this.rang, this.kommandeur, this.bild, this.decks = const []});
}

/// Verbindet eine Rangliste mit dem Katalog. Nachgeschlagen wird erst, wenn eine Zeile
/// gebraucht wird, und dann nur einmal - bei Commander sind es ueber 1.500 Zeilen.
class SpielMetaTafel {
  final SpielKatalog katalog;
  final SpielMeta meta;
  final MetaTabelle tabelle;

  SpielMetaTafel(this.katalog, this.meta, this.tabelle);

  final Map<MetaZeile, DruckKarte?> _kommandeure = Map.identity();
  final Map<MetaZeile, DruckKarte?> _bilder = Map.identity();
  final Map<TurnierDeck, ListenAbgleich> _listen = Map.identity();

  List<TurnierDeck> decks(MetaZeile z) => meta.decks[z.listen] ?? const [];

  DruckKarte? kommandeur(MetaZeile z) => !tabelle.kommandeur
      ? null
      : _kommandeure.putIfAbsent(z, () {
          final k = katalog.zumNamen(z.name);
          return k == null ? null : SpielKatalog.vorzeigedruck(k);
        });

  DruckKarte? bild(MetaZeile z) =>
      kommandeur(z) ?? _bilder.putIfAbsent(z, () => deckBild(katalog, z.name, decks(z).map(liste).firstOrNull));

  ListenAbgleich liste(TurnierDeck d) => _listen.putIfAbsent(
      d, () => ListenAbgleich.von(katalog, karten: d.karten, seite: d.seite, kommandeure: d.kommandeure));

  /// Was von einem Decktyp in der Sammlung liegt: die am besten abgedeckte Liste. Ohne Liste
  /// zaehlt bei Commandern der Commander selbst.
  DeckCoverage? besitz(MetaZeile z, int Function(DruckKarte k) besitzVon) {
    DeckCoverage? beste;
    for (final d in decks(z)) {
      final b = liste(d).besitz(besitzVon);
      final c = DeckCoverage(b.hat, b.braucht);
      if (beste == null || c.ratio > beste.ratio) beste = c;
    }
    if (beste != null) return beste;
    final k = kommandeur(z);
    return k == null ? null : DeckCoverage(besitzVon(k) > 0 ? 1 : 0, 1);
  }

  /// Gefilterte und geordnete Zeilen. Die Raenge zaehlen nur Zeilen mit genug Partien.
  List<SpielMetaZeile> zeilen(
    SpielMetaFilter f,
    SpielMetaSortierung s, {
    required int Function(DruckKarte k) besitzVon,
  }) {
    final gesucht = falte(f.suche);
    final liste = <({MetaZeile z, int? rang, int stelle})>[];
    var rang = 0, stelle = 0;
    for (final z in tabelle.zeilen) {
      if (tabelle.art == MetaArt.commander && z.partien < f.minPartien) continue;
      final platz = z.stufe == null ? null : ++rang;
      stelle++;
      if (gesucht.isNotEmpty && !falte(z.name).contains(gesucht)) continue;
      if (f.gruppe != null && z.gruppe != f.gruppe) continue;
      if (f.farben.isNotEmpty && tabelle.kommandeur && !_farbenPassen(kommandeur(z), f.farben)) continue;
      if (f.besitz != MetaBesitz.alle && !f.besitz.passt(besitz(z, besitzVon))) continue;
      liste.add((z: z, rang: platz, stelle: stelle));
    }
    int nachStelle(({MetaZeile z, int? rang, int stelle}) a, ({MetaZeile z, int? rang, int stelle}) b) =>
        a.stelle.compareTo(b.stelle);
    switch (s) {
      case SpielMetaSortierung.rangliste:
        break;
      case SpielMetaSortierung.vorhanden:
        final stufen = {for (final e in liste) e.stelle: BesitzStufe.fuer(besitz(e.z, besitzVon)).index};
        liste.sort((a, b) {
          final c = stufen[a.stelle]!.compareTo(stufen[b.stelle]!);
          return c != 0 ? c : nachStelle(a, b);
        });
      case SpielMetaSortierung.quote:
        liste.sort((a, b) {
          final c = (b.z.quote ?? -1).compareTo(a.z.quote ?? -1);
          return c != 0 ? c : nachStelle(a, b);
        });
      case SpielMetaSortierung.gespielt:
        liste.sort((a, b) {
          final c = b.z.partien.compareTo(a.z.partien);
          return c != 0 ? c : nachStelle(a, b);
        });
      case SpielMetaSortierung.name:
        liste.sort((a, b) => falte(a.z.name).compareTo(falte(b.z.name)));
    }
    return [for (final e in liste) SpielMetaZeile(meta: e.z, rang: e.rang, decks: decks(e.z))];
  }

  static bool _farbenPassen(DruckKarte? k, Set<String> farben) {
    if (k == null) return false;
    final hat = k.karte.identitaet;
    return farben.every((f) => f == '-' ? hat.isEmpty : hat.contains(f));
  }
}

/// Eine Karte, die ein Deck zeigt: die, deren Name am besten zum Decknamen passt, sonst die
/// am haeufigsten gespielte. Laender und Energien nur, wenn es nichts anderes gibt.
DruckKarte? deckBild(SpielKatalog katalog, String name, ListenAbgleich? liste) {
  final woerter = falte(name).split(' ').where((w) => w.length > 2).toSet();
  if (liste == null) {
    // "Dragapult Dusknoir" ohne Liste: das laengste Stueck vom Anfang, das eine Karte ist
    final teile = falte(name).split(' ');
    for (var n = teile.length; n > 0; n--) {
      final anfang = teile.take(n).join(' ');
      final treffer = katalog.jeName['$anfang ex'] ?? katalog.jeName[anfang];
      if (treffer == null) continue;
      final drucke = [for (final i in treffer) SpielKatalog.vorzeigedruck(katalog.spielkarten[i])]
        ..sort((a, b) => a.ordnung.compareTo(b.ordnung));
      return drucke.first;
    }
    return null;
  }
  if (liste.kommandeure.isNotEmpty) return liste.kommandeure.first;
  DruckKarte? beste;
  var punkte = -1;
  for (final e in liste.karten) {
    final k = e.karte.karte;
    final grund = k.art == 'LAND' || k.art == 'ENERGY';
    final gemeinsam = falte(k.name).split(' ').where(woerter.contains).length;
    final p = gemeinsam * 100 + (grund ? 0 : 20) + (k.art == 'POKEMON' ? 10 : 0) + e.anzahl.clamp(0, 9);
    if (p > punkte) {
      punkte = p;
      beste = e.karte;
    }
  }
  return beste;
}

/// Siegquote je Commander aus der Commander-Rangliste, nach Spielkarte. Zeilen fuer
/// Partner-Paare bleiben draussen - sie sagen nichts ueber den einzelnen Commander.
Map<String, MetaZeile> kommandeurQuoten(SpielMeta? meta, SpielKatalog katalog) {
  final tabelle = meta?.tabellen.where((t) => t.art == MetaArt.commander).firstOrNull;
  if (tabelle == null) return const {};
  final aus = <String, MetaZeile>{};
  for (final z in tabelle.zeilen) {
    if (!katalog.jeName.containsKey(falte(z.name))) continue;
    final k = katalog.zumNamen(z.name);
    if (k != null) aus.putIfAbsent(k.schluessel, () => z);
  }
  return aus;
}

/// Wonach die Precon-Decks geordnet werden.
enum PreconSortierung {
  neueste('Neueste zuerst', 'Neueste'),
  quote('Siegquote des Commanders', 'Siegquote'),
  vorhanden('Karten vorhanden', 'Vorhanden'),
  wert('Wert der Karten', 'Wert'),
  name('Name A–Z', 'Name A–Z');

  final String label;
  final String kurz;
  const PreconSortierung(this.label, this.kurz);
}
