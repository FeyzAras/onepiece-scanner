import 'dart:convert';

import 'card_model.dart';
import 'druck_karte.dart';

/// Name eines Sets aus `assets/sets.json`.
class SetInfo {
  final String code;

  /// Offizieller Produktname, z.B. "Romance Dawn". Null, wenn das Set kein eigenes
  /// Produkt ist - die EB04-Karten etwa stecken in zwei verschiedenen Boostern.
  final String? name;

  /// Produkte, in denen die Karten dieses Sets enthalten sind, falls es keinen
  /// eigenen Namen gibt.
  final List<String> enthalten;

  /// Erscheinungstag (ISO), wo der Katalog ihn kennt.
  final String datum;

  const SetInfo({required this.code, this.name, this.enthalten = const [], this.datum = ''});

  static Map<String, SetInfo> ausKatalog(SpielKatalog katalog) =>
      {for (final s in katalog.sets) s.code: SetInfo(code: s.code, name: s.name, datum: s.datum)};

  String get anzeigename {
    if (name != null && name!.isNotEmpty) return name!;
    if (enthalten.isNotEmpty) return 'enthalten in ${enthalten.join(' und ')}';
    return code;
  }

  /// Liest `assets/sets.json`. Unbrauchbare Eintraege werden uebersprungen.
  static Map<String, SetInfo> parseAll(String raw) {
    try {
      final liste = jsonDecode(raw);
      if (liste is! List) return const {};
      final ergebnis = <String, SetInfo>{};
      for (final e in liste.whereType<Map>()) {
        final code = e['code'];
        if (code is! String || code.isEmpty) continue;
        final enthalten = e['enthalten'];
        ergebnis[code] = SetInfo(
          code: code,
          name: e['name'] is String ? e['name'] as String : null,
          enthalten: enthalten is List ? enthalten.map((x) => '$x').toList() : const [],
        );
      }
      return ergebnis;
    } catch (_) {
      return const {};
    }
  }
}

/// Woraus ein Master-Set besteht.
enum SetTeil {
  /// Die Karten des normalen Sets.
  grund,

  /// Parallelen, geheime Karten, Sondermotive.
  extra,

  /// Foil bzw. Reverse Holo, wo es die Karte auch ohne gibt.
  foil,
}

typedef FehlKarte = ({OpCard karte, SetTeil teil});

/// Wie weit ein Set gesammelt ist.
class SetFortschritt {
  final String code;
  final SetInfo? info;

  /// Grundkarten = normales Artwork. Danach zaehlt ein Set als komplett.
  final int grundGesamt;
  final int grundBesessen;

  /// Alt-Arts werden getrennt gezaehlt - wie bei Sammlern ueblich. Sie machen ein Set
  /// nicht "unvollstaendig", sind aber eine eigene Jagd. Gezaehlt werden nur Parallelen
  /// aus dem eigenen Produkt des Sets, siehe [SetProgress.gehoertZumSet].
  final int altGesamt;
  final int altBesessen;

  /// Das Master-Set: jedes Motiv und jede Foil-Fassung einzeln gezaehlt. Wer eine Karte nur als
  /// Foil hat, dem fehlt hier die normale - im normalen Set reicht das eine Exemplar.
  final int masterGesamt;
  final int masterBesessen;

  final List<OpCard> _offen;
  final List<FehlKarte> Function() _masterOffen;
  final double Function(OpCard card) _preisVon;

  /// Fehlende Grundkarten, guenstigste zuerst. Sortiert wird erst beim Ansehen: Magic hat ueber
  /// 700 Sets, und meist oeffnet man keines davon.
  late final List<OpCard> fehlend = _nachPreis(_offen, (k) => k);

  /// Was zum Master-Set fehlt, guenstigste zuerst.
  late final List<FehlKarte> masterFehlend = _nachPreis(_masterOffen(), (f) => f.karte);

  /// Karten ohne Preis ans Ende - sie sind nicht umsonst, ihr Preis ist nur unbekannt.
  List<T> _nachPreis<T>(List<T> liste, OpCard Function(T x) karte) {
    final preise = {for (final x in liste) karte(x).id: _preisVon(karte(x))};
    return [...liste]..sort((a, b) {
        final ia = karte(a).id, ib = karte(b).id;
        final pa = preise[ia]!, pb = preise[ib]!;
        if ((pa > 0) != (pb > 0)) return pa > 0 ? -1 : 1;
        final p = pa.compareTo(pb);
        return p != 0 ? p : ia.compareTo(ib);
      });
  }

  /// Was es zum aktuellen Preis kosten wuerde, die Grundkarten zu komplettieren.
  final double kostenKomplett;

  /// Wie viele der fehlenden Karten keinen Preis haben - dann ist [kostenKomplett]
  /// eine Untergrenze.
  final int ohnePreis;

  SetFortschritt({
    required this.code,
    required this.info,
    required this.grundGesamt,
    required this.grundBesessen,
    required this.altGesamt,
    required this.altBesessen,
    required this.masterGesamt,
    required this.masterBesessen,
    required this._offen,
    required this._masterOffen,
    required this._preisVon,
    required this.kostenKomplett,
    required this.ohnePreis,
  });

  double get anteil => grundGesamt == 0 ? 0 : grundBesessen / grundGesamt;
  bool get komplett => grundGesamt > 0 && grundBesessen >= grundGesamt;
  bool get angefangen => grundBesessen > 0 || altBesessen > 0;

  /// Gibt es ueber das normale Set hinaus etwas zu sammeln?
  bool get hatMaster => masterGesamt > grundGesamt;
  double get masterAnteil => masterGesamt == 0 ? 0 : masterBesessen / masterGesamt;
  bool get masterKomplett => masterGesamt > 0 && masterBesessen >= masterGesamt;
  String get anzeigename => info?.anzeigename ?? code;
}

class SetProgress {
  /// Zaehlt ein Motiv zu seinem Set?
  ///
  /// Die Normalversion immer. Weitere Motive nur, wenn sie aus dem eigenen Produkt des Sets
  /// stammen: Die Parallele aus dem OP01-Booster gehoert zu OP01, der Nachdruck derselben
  /// Nummer aus "The Best" (PRB-01) nicht - sonst waeren OP01 bis OP10 durch 317 PRB-Motive
  /// scheinbar nie vollstaendig. Motive ohne Produktangabe (aeltere Kataloge) zaehlen mit,
  /// wie bisher.
  static bool gehoertZumSet(OpCard karte) {
    if (!karte.alt || karte is DruckKarte) return true;
    if (karte.produkt == null && karte.produktSets.isEmpty) return true;
    return karte.produktSets.contains(karte.setCode);
  }

  /// Berechnet den Fortschritt je Set.
  ///
  /// [besessen] enthaelt die Karten-IDs der Sammlung - Dubletten zaehlen einmal.
  /// Karten, die nur auf Japanisch erschienen sind, zaehlen nicht zur Gesamtzahl:
  /// Die Erkennung ist auf den englischen Druck ausgelegt, und ein englisches Set waere
  /// sonst nie komplett.
  ///
  /// Im normalen Set zaehlen Foil-Karten als die Karte selbst - eine reicht. Im Master-Set
  /// zaehlt jede Fassung einzeln.
  ///
  /// Sortierung: angefangene Sets nach Fortschritt, danach die uebrigen nach Code - bei den
  /// anderen Spielen neueste zuerst, wie im Katalog.
  static List<SetFortschritt> berechnen({
    required List<OpCard> katalog,
    required Set<String> besessen,
    required double Function(OpCard card) preisVon,
    Map<String, SetInfo> infos = const {},
  }) {
    final hatNormal = <String>{}, hatFoil = <String>{};
    for (final id in besessen) {
      id.endsWith(foilEndung) ? hatFoil.add(id.substring(0, id.length - foilEndung.length)) : hatNormal.add(id);
    }
    bool zweiFassungen(OpCard k) => k is DruckKarte && k.fassungen == 3;

    final proSet = <String, List<OpCard>>{};
    for (final karte in katalog) {
      if (karte.jpOnly || !gehoertZumSet(karte)) continue;
      proSet.putIfAbsent(karte.setCode, () => []).add(karte);
    }

    final ergebnis = <SetFortschritt>[];
    final platz = <String, int>{};
    for (final eintrag in proSet.entries) {
      platz[eintrag.key] = eintrag.value.first.ordnung;
      var grundGesamt = 0, grundBesessen = 0, altGesamt = 0, altBesessen = 0, ohnePreis = 0;
      var masterGesamt = 0, masterBesessen = 0;
      var kosten = 0.0;
      final fehlend = <OpCard>[];

      for (final karte in eintrag.value) {
        final id = karte.id, zwei = zweiFassungen(karte);
        final normal = hatNormal.contains(id), foil = hatFoil.contains(id);
        final hat = normal || foil;
        masterGesamt += zwei ? 2 : 1;
        if (hat) masterBesessen += zwei && normal && foil ? 2 : 1;
        if (karte.zusatz) {
          altGesamt++;
          if (hat) altBesessen++;
        } else {
          grundGesamt++;
          if (hat) {
            grundBesessen++;
          } else {
            fehlend.add(karte);
            final preis = preisVon(karte);
            if (preis > 0) {
              kosten += preis;
            } else {
              ohnePreis++;
            }
          }
        }
      }

      ergebnis.add(SetFortschritt(
        code: eintrag.key,
        info: infos[eintrag.key],
        grundGesamt: grundGesamt,
        grundBesessen: grundBesessen,
        altGesamt: altGesamt,
        altBesessen: altBesessen,
        masterGesamt: masterGesamt,
        masterBesessen: masterBesessen,
        offen: fehlend,
        masterOffen: () => [
          for (final k in eintrag.value) ...[
            if (!hatNormal.contains(k.id) && (zweiFassungen(k) || !hatFoil.contains(k.id)))
              (karte: k, teil: k.zusatz ? SetTeil.extra : SetTeil.grund),
            if (zweiFassungen(k) && !hatFoil.contains(k.id)) (karte: (k as DruckKarte).alsFoil()!, teil: SetTeil.foil),
          ],
        ],
        preisVon: preisVon,
        kostenKomplett: kosten,
        ohnePreis: ohnePreis,
      ));
    }

    ergebnis.sort((a, b) {
      if (a.angefangen != b.angefangen) return a.angefangen ? -1 : 1;
      if (a.angefangen) {
        final p = b.anteil.compareTo(a.anteil);
        if (p != 0) return p;
      }
      final p = platz[a.code]!.compareTo(platz[b.code]!);
      return p != 0 ? p : a.code.compareTo(b.code);
    });
    return ergebnis;
  }
}
