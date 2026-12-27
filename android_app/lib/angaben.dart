import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'card_model.dart';
import 'spiel.dart';

/// Sprache eines Exemplars. [code] steht in der gespeicherten Sammlung und darf sich nie aendern.
enum Sprache {
  de('de', 'Deutsch', 'German'),
  en('en', 'Englisch', 'English'),
  fr('fr', 'Französisch', 'French'),
  it('it', 'Italienisch', 'Italian'),
  es('es', 'Spanisch', 'Spanish'),
  pt('pt', 'Portugiesisch', 'Portuguese'),
  ja('ja', 'Japanisch', 'Japanese'),
  ko('ko', 'Koreanisch', 'Korean'),
  zhs('zhs', 'Chinesisch (vereinfacht)', 'Simplified Chinese'),
  zht('zht', 'Chinesisch (traditionell)', 'Traditional Chinese'),
  ru('ru', 'Russisch', 'Russian');

  final String code;
  final String label;

  /// Ausgeschrieben auf Englisch - so steht sie in der Cardmarket-Datei.
  final String englisch;

  const Sprache(this.code, this.label, this.englisch);

  static Sprache? vonCode(Object? code) => values.where((s) => s.code == code).firstOrNull;

  /// Aufgedruckte Kuerzel und Schreibweisen anderer Apps, die nicht [code] oder Name sind.
  static const _auch = {
    'jp': ja, 'kr': ko, 'sp': es, 'cs': zhs, 'ct': zht, 'zh': zhs, 'zh cn': zhs, 'zh tw': zht, //
    'chinese': zhs, 'chinesisch': zhs, 's chinese': zhs, 't chinese': zht, //
    'chinese simplified': zhs, 'chinese traditional': zht, //
    'pt br': pt, 'brazilian portuguese': pt, 'portuguese (brazil)': pt,
  };

  /// "German", "Deutsch", "DE", "S-Chinese". Null, wenn nichts davon passt.
  static Sprache? ausText(String text) {
    final t = _glatt(text);
    if (t.isEmpty) return null;
    return values.where((s) => s.code == t || s.label.toLowerCase() == t || s.englisch.toLowerCase() == t).firstOrNull ??
        _auch[t];
  }

  /// Cardmarkets Nummern der Sprachen (Spalte `idLanguage`).
  static Sprache? ausCardmarketNummer(String text) {
    const reihe = [en, fr, de, es, it, zhs, ja, pt, ru, ko, zht];
    final n = int.tryParse(text.trim()) ?? 0;
    return n >= 1 && n <= reihe.length ? reihe[n - 1] : null;
  }

  /// Reihenfolge der Auswahl. One Piece und Fusion World gibt es vor allem auf Englisch und
  /// Japanisch, die anderen Spiele auch auf Deutsch.
  static List<Sprache> fuer(Spiel spiel) {
    if (spiel.vieleAusgaben) return values;
    const vorn = [en, ja, fr, zhs, zht, ko];
    return [...vorn, for (final s in values) if (!vorn.contains(s)) s];
  }
}

/// Zustand eines Exemplars nach Cardmarkets Stufen. [code] steht in der gespeicherten Sammlung.
enum Zustand {
  mt('MT', 'Mint', 'makellos, wie frisch gedruckt'),
  nm('NM', 'Near Mint', 'wirkt ungespielt, höchstens winzige Spuren'),
  ex('EX', 'Excellent', 'leichte Spuren an Rand oder Ecken'),
  gd('GD', 'Good', 'sichtbar bespielt'),
  lp('LP', 'Light Played', 'deutlich bespielt, mit Hülle noch spielbar'),
  pl('PL', 'Played', 'stark abgenutzt'),
  po('PO', 'Poor', 'beschädigt');

  final String code;
  final String label;
  final String text;

  const Zustand(this.code, this.label, this.text);

  static Zustand? vonCode(Object? code) => values.where((z) => z.code == code).firstOrNull;

  /// Stufen anderer Apps. Die amerikanische Skala kennt kein "Excellent": Ihr "Lightly Played"
  /// ist deren zweite Stufe und nicht Cardmarkets fuenfte.
  static const _auch = {
    'm': mt, 'lightly played': ex, 'good (lightly played)': gd, 'moderately played': gd, 'mp': gd, //
    'heavily played': pl, 'hp': pl, 'damaged': po, 'dmg': po,
  };

  /// "NM", "Near Mint", "near_mint", "Lightly Played Foil". Null, wenn nichts davon passt.
  static Zustand? ausText(String text) {
    final t = _glatt(text).replaceFirst(RegExp(r'\s+(reverse\s+)?(holo)?foil$'), '');
    if (t.isEmpty) return null;
    return values.where((z) => z.code.toLowerCase() == t || z.label.toLowerCase() == t).firstOrNull ?? _auch[t];
  }
}

String _glatt(String text) => text.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), ' ');

/// Was ein einzelnes Exemplar ausmacht ausser der Karte: Sprache, Zustand und ob es zum Tauschen
/// bereitliegt. Fehlt eine Angabe, hat der Nutzer sie nie gemacht - so sind alle Karten von vor
/// v0.20.
class Angaben {
  final Sprache? sprache;
  final Zustand? zustand;
  final bool tausch;

  const Angaben({this.sprache, this.zustand, this.tausch = false});

  static const leer = Angaben();

  /// "Deutsch · NM". Leer ohne Angabe.
  String get kurz => [?sprache?.label, ?zustand?.code].join(' · ');

  /// Diese Angaben fuer eine neue Karte - ohne den Tausch-Merker, und was es nur auf Japanisch
  /// gibt, ist japanisch.
  Angaben fuerNeue(OpCard karte) => Angaben(sprache: karte.jpOnly ? Sprache.ja : sprache, zustand: zustand);

  /// Dieselben Angaben mit der Sprache, die der Scanner auf der Karte las.
  ///
  /// [sicher]: Das Sprachkuerzel oder ein deutscher Name stand da. Sonst war nur der englische
  /// Name zu lesen. Den tragen bei Pokémon auch italienische und spanische Karten - er
  /// widerlegt nur, dass die Karte deutsch ist.
  Angaben gelesen(Sprache? auf, {required bool sicher}) =>
      auf != null && (sicher || sprache == Sprache.de) ? Angaben(sprache: auf, zustand: zustand, tausch: tausch) : this;

  Angaben mitTausch(bool an) => Angaben(sprache: sprache, zustand: zustand, tausch: an);

  /// Nur gesetzte Felder - eine Sammlung ohne Angaben sieht gespeichert aus wie frueher.
  Map<String, dynamic> toJson() => {
        if (sprache != null) 'spr': sprache!.code,
        if (zustand != null) 'zst': zustand!.code,
        if (tausch) 'tausch': true,
      };

  static Angaben fromJson(Map<dynamic, dynamic> j) {
    final a = Angaben(sprache: Sprache.vonCode(j['spr']), zustand: Zustand.vonCode(j['zst']), tausch: j['tausch'] == true);
    return a == leer ? leer : a;
  }

  @override
  bool operator ==(Object other) =>
      other is Angaben && other.sprache == sprache && other.zustand == zustand && other.tausch == tausch;

  @override
  int get hashCode => Object.hash(sprache, zustand, tausch);
}

/// Was an Exemplaren geaendert werden soll. Null heisst "bleibt, wie es ist" - bei mehreren
/// Karten auf einmal haben die einzelnen verschiedene Angaben. `(null,)` nimmt die Angabe weg.
class AngabenAenderung {
  final (Sprache?,)? sprache;
  final (Zustand?,)? zustand;
  final bool? tausch;

  const AngabenAenderung({this.sprache, this.zustand, this.tausch});

  bool get leer => sprache == null && zustand == null && tausch == null;

  Angaben auf(Angaben a) => Angaben(
        sprache: sprache == null ? a.sprache : sprache!.$1,
        zustand: zustand == null ? a.zustand : zustand!.$1,
        tausch: tausch ?? a.tausch,
      );
}

/// Sprache und Zustand fuer neue Karten, je Spiel gemerkt.
class AngabenVorgabe {
  static String _key(Spiel spiel) => 'angaben_vorgabe_v1${spiel.bereich}';

  static Future<Angaben> laden(Spiel spiel) async {
    try {
      final roh = (await SharedPreferences.getInstance()).getString(_key(spiel));
      return roh == null ? Angaben.leer : Angaben.fromJson(jsonDecode(roh) as Map);
    } catch (_) {
      return Angaben.leer;
    }
  }

  static Future<void> speichern(Spiel spiel, Angaben a) async =>
      (await SharedPreferences.getInstance()).setString(_key(spiel), jsonEncode(a.toJson()));
}
