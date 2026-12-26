import 'dart:convert';
import 'dart:typed_data';

import 'card_model.dart';
import 'spiel.dart';

/// Endung der Foil- bzw. Reverse-Holo-Fassung an der Karten-ID ("NEO-266-FOIL").
const foilEndung = '-FOIL';

/// Schreibweise zum Vergleichen: klein, ohne Akzente und Satzzeichen, Woerter mit einem
/// Leerzeichen getrennt. Apostrophe fallen ganz weg ("Urza's" -> "urzas") - die Texterkennung
/// laesst sie mal aus und liest sie mal als Leerzeichen.
String falte(String text) {
  final aus = StringBuffer();
  var luecke = false;
  for (final r in text.toLowerCase().runes) {
    String? z;
    if ((r >= 0x61 && r <= 0x7A) || (r >= 0x30 && r <= 0x39)) {
      z = String.fromCharCode(r);
    } else if (r > 0x7F) {
      z = _ohneAkzent[r];
      if (z == '') continue;
    } else if (r == 0x27 || r == 0x60) {
      continue;
    }
    if (z == null) {
      luecke = true;
      continue;
    }
    if (luecke && aus.isNotEmpty) aus.write(' ');
    luecke = false;
    aus.write(z);
  }
  return aus.toString();
}

final Map<int, String> _ohneAkzent = () {
  final karte = <int, String>{};
  void setze(String zeichen, String als) {
    for (final r in zeichen.runes) {
      karte[r] = als;
    }
  }

  setze('àáâãäåāăą', 'a');
  setze('çćč', 'c');
  setze('èéêëēėę', 'e');
  setze('ìíîïīį', 'i');
  setze('ñńň', 'n');
  setze('òóôõöøōő', 'o');
  setze('ùúûüūůű', 'u');
  setze('ýÿ', 'y');
  setze('šśş', 's');
  setze('žźż', 'z');
  setze('ß', 'ss');
  setze('æ', 'ae');
  setze('œ', 'oe');
  setze('’‘´ʼ', '');
  return karte;
}();

/// "Ifrit (XVI)" -> "Ifrit". Bei Final Fantasy steht in Klammern, aus welchem Spiel eine Figur
/// stammt oder welche der gleichnamigen Karten gemeint ist - auf der Karte steht das nicht.
String ohneKlammern(String name) => name.replaceAll(_klammerRe, '').trim();

final _klammerRe = RegExp(r'\s*\([^()]*\)');

/// Kartennummer zum Vergleichen: gross, ohne fuehrende Nullen ("080" -> "80", "TG07" -> "TG7").
String nummerKurz(String nr) {
  final m = _nummerRe.firstMatch(nr);
  if (m == null) return nr.toUpperCase();
  return '${m.group(1)}${m.group(2)}${m.group(3)}'.toUpperCase();
}

final _nummerRe = RegExp(r'^([^0-9]*)0*(\d+)(.*)$');

/// Ein Set und seine Karten.
class SpielSet {
  /// Platz im Katalog, neuestes Set zuerst.
  final int platz;
  final String code;
  final String name;

  /// Erscheinungstag, ISO.
  final String datum;

  /// Aufgedruckte Zahl hinter dem Schraegstrich ("/198"). 0, wenn keine da ist.
  final int gesamt;

  /// Aufgedrucktes Kuerzel, wenn es vom Code abweicht ("SVI" bei Pokémon). Sonst leer.
  final String kuerzel;

  /// Cardmarkets Nummer der Ausgabe, 0 wenn unbekannt.
  final int idExpansion;

  final String suchName;
  final List<DruckKarte> karten = [];

  /// Merker der Suche, siehe [SpielKatalog.suchen].
  int sucheLauf = 0;
  int sucheMaske = 0;

  SpielSet({
    required this.platz,
    required this.code,
    required this.name,
    required this.datum,
    required this.gesamt,
    required this.kuerzel,
    required this.idExpansion,
  }) : suchName = '${code.toLowerCase()} ${kuerzel.toLowerCase()} ${falte(name)}';

  int get jahr => datum.length >= 4 ? int.tryParse(datum.substring(0, 4)) ?? 0 : 0;

  Map<String, DruckKarte>? _jeNummer;

  /// Karte zu einer Nummer genau wie im Katalog, Gross-/Kleinschreibung egal.
  DruckKarte? nummer(String nr) =>
      (_jeNummer ??= {for (final k in karten) k.nr.toUpperCase(): k})[nr.toUpperCase()];

  Map<String, List<DruckKarte>>? _jeKurz;

  /// Karten zu einer Nummer, wie sie auf der Karte steht - fuehrende Nullen egal.
  List<DruckKarte> aufgedruckt(String nr) {
    final index = _jeKurz ??= () {
      final m = <String, List<DruckKarte>>{};
      for (final k in karten) {
        m.putIfAbsent(nummerKurz(k.nr), () => []).add(k);
      }
      return m;
    }();
    return index[nummerKurz(nr)] ?? const [];
  }
}

/// Eine Spielkarte, unabhaengig von ihren Ausgaben: Name, Farben, Regeln.
class SpielKarte {
  final int platz;
  final String name;
  final String? nameDe;
  final String typText;

  /// Kartenart, z.B. CREATURE.
  final String art;
  final List<String> farben;

  /// Farbidentitaet fuer Commander. Bei anderen Spielen dieselben Farben.
  final List<String> identitaet;

  /// Manakosten, Tintenkosten - bei Pokémon die KP.
  final int kosten;

  /// Ein Bit je Turnierformat, Reihenfolge siehe spiel_decks.dart.
  final int formate;
  final int merkmale;

  /// Erlaubte Exemplare im Deck: 0 = wie im Spiel ueblich, 99 = beliebig viele.
  final int hoechstens;

  /// Kartennummer, wenn sie auf jeder Ausgabe steht (Fusion World, Final Fantasy). Sonst leer.
  final String nummer;
  final int kampfkraft;

  /// Englischer und deutscher Name zum Suchen.
  final String suchName;

  /// Alle Ausgaben, neueste zuerst.
  final List<DruckKarte> drucke = [];

  int sucheLauf = 0;
  int sucheMaske = 0;

  SpielKarte({
    required this.platz,
    required this.name,
    this.nameDe,
    required this.typText,
    required this.art,
    required this.farben,
    required this.identitaet,
    this.kosten = 0,
    this.formate = 0,
    this.merkmale = 0,
    this.hoechstens = 0,
    this.nummer = '',
    this.kampfkraft = 0,
  }) : suchName = nameDe == null ? falte(name) : '${falte(name)} ${falte(nameDe)}';

  bool hat(int merkmal) => merkmale & merkmal != 0;

  /// Schluessel zum Zaehlen, solange dieser Katalog geladen ist. Nicht speichern - ein neuer
  /// Katalog vergibt die Plaetze neu. Gespeichert werden immer Druck-IDs.
  late final String schluessel = nummer.isNotEmpty ? nummer.toUpperCase() : '#$platz';
}

/// Ein Druck in einem Set. Absichtlich klein gehalten: Magic hat ueber 100.000 davon. Alles,
/// was mehrere Drucke gemeinsam haben, steht in [karte] und [set].
class DruckKarte implements OpCard {
  final SpielSet set;
  final SpielKarte karte;

  /// Nummer im Set, wie im Katalog ("266", "TG07", "001-ALT").
  final String nr;

  @override
  final String rarity;

  /// Bild-Kennung, wird in die Vorlage des Katalogs eingesetzt.
  final String bild;
  final String? bildKlein;

  /// Welche Fassungen es gibt: 1 normal, 2 foil, 3 beides.
  final int fassungen;

  final int idProduct;
  final int idFoil;

  /// Genaue Cardmarket-Adresse "Set/Karte", wo die Quelle sie nennt (Lorcana).
  final String? cardmarketPfad;

  /// Name des Motivs, z.B. "Alternate Art".
  final String? motiv;

  @override
  final int ordnung;
  @override
  final bool foil;

  final KatalogKopf kopf;

  DruckKarte({
    required this.kopf,
    required this.set,
    required this.karte,
    required this.nr,
    required this.rarity,
    required this.bild,
    this.bildKlein,
    this.fassungen = 1,
    this.idProduct = 0,
    this.idFoil = 0,
    this.cardmarketPfad,
    this.motiv,
    required this.ordnung,
    this.foil = false,
  });

  /// Die Foil-Fassung dieses Drucks. Null, wenn es nur eine Fassung gibt - reine Foil-Drucke
  /// tragen keine Endung, ihre einzige Fassung ist der Druck selbst.
  DruckKarte? alsFoil() => fassungen != 3 || foil
      ? null
      : DruckKarte(
          kopf: kopf,
          set: set,
          karte: karte,
          nr: nr,
          rarity: rarity,
          bild: bild,
          bildKlein: bildKlein,
          fassungen: fassungen,
          idProduct: idFoil != 0 ? idFoil : idProduct,
          cardmarketPfad: cardmarketPfad,
          motiv: motiv,
          ordnung: ordnung,
          foil: true,
        );

  static final _altRe = RegExp(r'^(.+)-ALT(\d*)$');

  @override
  Spiel get spiel => kopf.spiel;

  @override
  String get id => foil ? '${set.code}-$nr$foilEndung' : '${set.code}-$nr';

  @override
  String get baseId {
    if (!nr.contains('-ALT')) return '${set.code}-$nr';
    return '${set.code}-${_altRe.firstMatch(nr)?.group(1) ?? nr}';
  }

  @override
  bool get alt => foil || nr.contains('-ALT');

  /// Alles hinter der aufgedruckten Zahl: "201/198" bei Pokémon, Enchanted bei Lorcana, die
  /// Schaukasten-Motive bei Magic. Foil ist keine eigene Karte.
  @override
  bool get zusatz {
    if (nr.contains('-ALT')) return true;
    if (set.gesamt == 0) return false;
    final zahl = int.tryParse(nr);
    return zahl == null || zahl > set.gesamt;
  }

  @override
  int? get produktNr => idProduct == 0 ? null : idProduct;

  @override
  String get name => karte.name;
  @override
  String? get nameDe => karte.nameDe;
  @override
  String get cardType => karte.art;
  @override
  String get typText => karte.typText;
  @override
  List<String> get colors => karte.farben;
  @override
  String get color => karte.farben.map(spiel.farbName).join('/');
  @override
  int? get power => karte.kampfkraft == 0 ? null : karte.kampfkraft;
  @override
  int? get costLife => karte.kosten;
  @override
  int? get counter => null;
  @override
  List<String> get types => const [];
  @override
  String? get produkt => set.name;
  @override
  List<String> get produktSets => [set.code];
  @override
  String get effect => '';
  @override
  CardPrice? get price => null;
  @override
  String? get imgHash => null;
  @override
  bool get jpOnly => false;
  @override
  List<double> get priceOptions => const [];
  @override
  bool get hasPriceChoice => false;
  @override
  String get game => spiel.name;
  @override
  String get setCode => set.code;
  @override
  String get gruppe => karte.schluessel;
  @override
  bool get istNachdruck => false;

  @override
  int get motivIndex {
    if (foil) return 1;
    final m = nr.contains('-ALT') ? _altRe.firstMatch(nr) : null;
    if (m == null) return 0;
    return m.group(2)!.isEmpty ? 1 : int.parse(m.group(2)!);
  }

  @override
  String get motivName {
    final motivText = nr.contains('-ALT') ? motiv ?? 'Parallele' : null;
    if (foil) return [?motivText, spiel.foilName ?? 'Foil'].join(' · ');
    if (motivText != null) return motivText;
    return fassungen == 2 ? 'nur ${spiel.foilName ?? 'Foil'}' : 'Normal';
  }

  @override
  String? get img => kopf.adresse(kopf.vorlage, bild);
  @override
  String? get imgKlein => kopf.adresse(kopf.vorlageKlein, bildKlein ?? bild);
}

/// Was alle Karten eines Katalogs gemeinsam haben.
class KatalogKopf {
  final String spielId;
  final String vorlage;
  final String vorlageKlein;

  const KatalogKopf({required this.spielId, required this.vorlage, required this.vorlageKlein});

  /// Ueber die Kennung statt als Feld: Der Katalog wird in einem eigenen Isolate gelesen, und
  /// [Spiel] soll dabei dasselbe Objekt bleiben.
  Spiel get spiel => Spiel.finde(spielId)!;

  /// Setzt die Bild-Kennung ein. `{1}` und `{2}` sind ihre ersten beiden Zeichen (Scryfall).
  String? adresse(String vorlage, String x) {
    if (x.isEmpty || vorlage.isEmpty) return null;
    var url = vorlage;
    if (url.contains('{1}')) {
      if (x.length < 2) return null;
      url = url.replaceFirst('{1}', x[0]).replaceFirst('{2}', x[1]);
    }
    return url.replaceFirst('{x}', x);
  }
}

/// Der Kartenkatalog eines Spiels, wie scripts/spiele/lauf.js ihn schreibt.
class SpielKatalog {
  final KatalogKopf kopf;

  /// Neueste zuerst.
  final List<SpielSet> sets;
  final List<SpielKarte> spielkarten;

  /// Alle Drucke in Album-Reihenfolge.
  final List<DruckKarte> karten;

  /// Gefalteter Name (englisch, deutsch, bei "A // B" auch nur A) -> Plaetze in [spielkarten].
  final Map<String, List<int>> jeName;

  SpielKatalog._(this.kopf, this.sets, this.spielkarten, this.karten, this.jeName)
      : jeCode = {for (final s in sets) s.code: s};

  final Map<String, SpielSet> jeCode;

  Spiel get spiel => kopf.spiel;

  /// Liest den Katalog. Null, wenn er nicht zu gebrauchen ist. Aufruf am besten in einem
  /// eigenen Isolate - bei Magic dauert das eine Weile.
  static SpielKatalog? parse(String roh) {
    try {
      final j = jsonDecode(roh);
      if (j is! Map || j['v'] != 1) return null;
      final spielId = '${j['spiel']}';
      if (Spiel.finde(spielId) == null) return null;
      final kopf = KatalogKopf(spielId: spielId, vorlage: '${j['bild'] ?? ''}', vorlageKlein: '${j['klein'] ?? j['bild'] ?? ''}');

      final typen = [for (final t in j['typen'] as List) (text: '${(t as List)[0]}', art: '${t[1]}')];
      final farbListen = <String, List<String>>{};
      List<String> farben(Object? x) {
        final s = x is String ? x : '';
        return farbListen[s] ??= List.unmodifiable(s.split('').where((c) => c.isNotEmpty));
      }

      int zahl(List l, int i) => i < l.length && l[i] is num ? (l[i] as num).toInt() : 0;
      String? text(List l, int i) => i < l.length && l[i] is String && (l[i] as String).isNotEmpty ? l[i] as String : null;

      final spielkarten = <SpielKarte>[];
      final jeName = <String, List<int>>{};
      void merke(String name, int platz) {
        final n = falte(name);
        if (n.isEmpty) return;
        final liste = jeName[n];
        if (liste == null) {
          jeName[n] = [platz];
        } else if (liste.last != platz) {
          liste.add(platz);
        }
      }

      for (final g in (j['gruppen'] as List).cast<List>()) {
        final platz = spielkarten.length;
        final name = '${g[0]}';
        final de = text(g, 1);
        final typ = typen[zahl(g, 2)];
        final eigene = farben(g[3]);
        final identitaet = g[4];
        spielkarten.add(SpielKarte(
          platz: platz,
          name: name,
          nameDe: de,
          typText: typ.text,
          art: typ.art,
          farben: eigene,
          identitaet: identitaet == '-' ? const [] : (identitaet is String && identitaet.isNotEmpty ? farben(identitaet) : eigene),
          kosten: zahl(g, 5),
          formate: zahl(g, 6),
          merkmale: zahl(g, 7),
          hoechstens: zahl(g, 8),
          nummer: text(g, 9) ?? '',
          kampfkraft: zahl(g, 10),
        ));
        for (final n in [name, ?de]) {
          merke(n, platz);
          final trenner = n.indexOf(' // ');
          if (trenner > 0) merke(n.substring(0, trenner), platz);
          if (spielId == 'ff') merke(ohneKlammern(n), platz);
        }
      }

      // Seltenheiten wiederholen sich hunderttausendfach - je Text ein Objekt genuegt
      final texte = <String, String>{};
      final sets = <SpielSet>[];
      final karten = <DruckKarte>[];
      final jeSet = j['karten'] as Map;
      for (final s in (j['sets'] as List).cast<List>()) {
        final set = SpielSet(
          platz: sets.length,
          code: '${s[0]}',
          name: '${s[1]}',
          datum: text(s, 2) ?? '',
          gesamt: zahl(s, 3),
          kuerzel: text(s, 4) ?? '',
          idExpansion: zahl(s, 5),
        );
        sets.add(set);
        for (final k in ((jeSet[set.code] ?? const []) as List).cast<List>()) {
          final selten = '${k[2]}';
          final karte = spielkarten[zahl(k, 1)];
          final druck = DruckKarte(
            kopf: kopf,
            set: set,
            karte: karte,
            nr: '${k[0]}',
            rarity: texte[selten] ??= selten,
            bild: text(k, 3) ?? '',
            fassungen: zahl(k, 4),
            idProduct: zahl(k, 5),
            idFoil: zahl(k, 6),
            cardmarketPfad: text(k, 7),
            bildKlein: text(k, 8),
            motiv: text(k, 9),
            ordnung: karten.length,
          );
          set.karten.add(druck);
          karte.drucke.add(druck);
          karten.add(druck);
        }
      }
      if (karten.isEmpty) return null;
      return SpielKatalog._(kopf, sets, spielkarten, karten, jeName);
    } catch (_) {
      return null;
    }
  }

  static SpielKatalog? parseBytes(Uint8List bytes) {
    try {
      return parse(utf8.decode(bytes));
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------------ Nachschlagen

  final Map<String, DruckKarte> _foils = {};

  /// Karte zu einer ID wie "NEO-266", "NEO-266-FOIL" oder "FB01-001-ALT2".
  DruckKarte? karte(String id) {
    final trenner = id.indexOf('-');
    if (trenner <= 0) return null;
    final gross = id.toUpperCase();
    final set = jeCode[gross.substring(0, trenner)];
    if (set == null) return null;
    final rest = gross.substring(trenner + 1);
    final genau = set.nummer(rest);
    if (genau != null || !rest.endsWith(foilEndung)) return genau;
    final normal = set.nummer(rest.substring(0, rest.length - foilEndung.length));
    if (normal == null) return null;
    // Reine Foil-Drucke gibt es nur in einer Fassung
    if (normal.fassungen == 2) return normal;
    final schon = _foils[gross];
    if (schon != null) return schon;
    final foil = normal.alsFoil();
    if (foil != null) _foils[gross] = foil;
    return foil;
  }

  DruckKarte? foilVon(DruckKarte k) => k.foil ? k : (k.fassungen == 3 ? karte('${k.id}$foilEndung') : null);

  /// Die Spielkarte zu einem Namen, wie er in Decklisten steht. Null, wenn es keine oder
  /// mehrere gibt.
  SpielKarte? zumNamen(String name) {
    final n = falte(name);
    final treffer = jeName[n] ?? jeName[falte(name.split('//').first.split('/').first)];
    if (treffer == null) return null;
    if (treffer.length == 1) return spielkarten[treffer.single];
    final genau = treffer.where((i) => falte(spielkarten[i].name) == n).toList();
    return genau.length == 1 ? spielkarten[genau.single] : null;
  }

  Map<int, DruckKarte>? _jeProdukt;

  /// Karte zu Cardmarkets Produktnummer - fuer den Import eines Bestandsexports.
  DruckKarte? produkt(int idProduct) {
    final index = _jeProdukt ??= () {
      final m = <int, DruckKarte>{};
      final doppelt = <int>{};
      void merke(int id, DruckKarte? k) {
        if (id == 0 || k == null) return;
        if (m.containsKey(id)) doppelt.add(id);
        m[id] = k;
      }

      for (final k in karten) {
        merke(k.idProduct, k);
        if (k.idFoil != 0 && k.idFoil != k.idProduct) merke(k.idFoil, foilVon(k));
      }
      doppelt.forEach(m.remove);
      return m;
    }();
    return index[idProduct];
  }

  // ------------------------------------------------------------------------ Suche

  int _lauf = 0;

  /// Prueft Drucke gegen eine Suchanfrage: Jedes Wort muss im Namen, im Set, in der Nummer
  /// oder in der Seltenheit vorkommen.
  ///
  /// Namen und Sets werden je Anfrage nur einmal durchsucht (34.000 statt 104.000 Texte), das
  /// Ergebnis steht als Bitmuster an Karte und Set.
  bool Function(DruckKarte k) pruefer(String anfrage) {
    final woerter = falte(anfrage).split(' ').where((w) => w.isNotEmpty).take(20).toList();
    if (woerter.isEmpty) return (_) => true;
    final lauf = ++_lauf;
    final alle = (1 << woerter.length) - 1;
    final kurz = [for (final w in woerter) nummerKurz(w).toLowerCase()];
    final ziffer = [for (final w in woerter) w.contains(_zifferRe)];
    final jeSelten = <String, int>{};

    int maske(bool Function(String wort) passt) {
      var m = 0;
      for (var i = 0; i < woerter.length; i++) {
        if (passt(woerter[i])) m |= 1 << i;
      }
      return m;
    }

    return (k) {
      final karte = k.karte;
      if (karte.sucheLauf != lauf) {
        karte.sucheLauf = lauf;
        karte.sucheMaske = maske((w) => karte.suchName.contains(w) || (karte.nummer.isNotEmpty && _kompakt(karte.nummer).contains(w)));
      }
      final set = k.set;
      if (set.sucheLauf != lauf) {
        set.sucheLauf = lauf;
        set.sucheMaske = maske(set.suchName.contains);
      }
      var m = karte.sucheMaske | set.sucheMaske;
      if (m == alle) return true;
      m |= jeSelten[k.rarity] ??= maske((w) => _seltenText(k).contains(w));
      if (m == alle) return true;
      // Was jetzt noch fehlt, ist die Nummer - oder das Motiv. Die Nummer nur dann aufbereiten,
      // wenn das Wort ueberhaupt eine Ziffer hat: Diese Stelle laeuft bei Magic 100.000-mal
      String? nr;
      for (var i = 0; i < woerter.length; i++) {
        if (m & (1 << i) != 0) continue;
        final w = woerter[i];
        if (ziffer[i]) {
          nr ??= nummerKurz(k.nr).toLowerCase();
          if (nr == kurz[i] || w == '${set.code.toLowerCase()}$nr' || w == _kompakt(k.id)) continue;
        }
        if (w == 'foil' && k.fassungen & 2 != 0) continue;
        if (k.alt && ('parallele alt art'.contains(w) || (k.motiv != null && falte(k.motiv!).contains(w)))) continue;
        return false;
      }
      return true;
    };
  }

  static final _zifferRe = RegExp(r'\d');

  static String _kompakt(String s) => s.toLowerCase().replaceAll(_nichtWort, '');
  static final _nichtWort = RegExp(r'[^a-z0-9]');

  String _seltenText(DruckKarte k) =>
      '${falte(k.rarity)} ${falte(spiel.seltenheitName(k.rarity))} ${falte(spiel.seltenheitKurz(k.rarity))}';

  /// Spielkarten zu einer Anfrage, die besten zuerst: Name genau, Name beginnt so, enthaelt
  /// sie, dann der Rest. Je Karte ein Druck - der neueste, auf den die Anfrage passt.
  List<DruckKarte> suchen(String anfrage, {int max = 150, bool Function(SpielKarte k)? nur}) {
    final ganz = falte(anfrage);
    if (ganz.isEmpty) return const [];
    final passt = pruefer(anfrage);
    final eimer = List.generate(4, (_) => <DruckKarte>[]);
    for (final karte in spielkarten) {
      if (nur != null && !nur(karte)) continue;
      DruckKarte? treffer;
      for (final d in karte.drucke) {
        if (passt(d)) {
          treffer = d;
          break;
        }
      }
      if (treffer == null) continue;
      final name = falte(karte.name), de = karte.nameDe == null ? '' : falte(karte.nameDe!);
      final rang = name == ganz || de == ganz
          ? 0
          : name.startsWith(ganz) || de.startsWith(ganz)
              ? 1
              : karte.suchName.contains(ganz)
                  ? 2
                  : 3;
      eimer[rang].add(treffer);
    }
    final liste = <DruckKarte>[];
    for (final e in eimer) {
      if (liste.length >= max) break;
      e.sort((a, b) => a.name.compareTo(b.name));
      liste.addAll(e.take(max - liste.length));
    }
    return liste;
  }

  /// Der Druck, der eine Spielkarte zeigt, wenn keine bestimmte Ausgabe gemeint ist: die
  /// neueste schon erschienene mit normaler Fassung und Cardmarket-Produkt.
  static DruckKarte vorzeigedruck(SpielKarte k, {String? heute}) {
    final tag = heute ?? DateTime.now().toIso8601String().substring(0, 10);
    DruckKarte? ersatz;
    for (final d in k.drucke) {
      if (d.set.datum.compareTo(tag) > 0) continue;
      ersatz ??= d;
      if (d.fassungen & 1 != 0 && d.idProduct != 0) return d;
    }
    return ersatz ?? k.drucke.first;
  }
}
