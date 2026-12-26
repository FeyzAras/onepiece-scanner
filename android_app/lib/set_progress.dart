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

  final List<OpCard> _offen;
  final double Function(OpCard card) _preisVon;

  /// Fehlende Grundkarten, guenstigste zuerst. Sortiert wird erst beim Ansehen: Magic hat ueber
  /// 700 Sets, und meist oeffnet man keines davon.
  late final List<OpCard> fehlend = () {
    final preise = {for (final k in _offen) k: _preisVon(k)};
    return [..._offen]..sort((a, b) {
        final p = preise[a]!.compareTo(preise[b]!);
        return p != 0 ? p : a.id.compareTo(b.id);
      });
  }();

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
    required this._offen,
    required this._preisVon,
    required this.kostenKomplett,
    required this.ohnePreis,
  });

  double get anteil => grundGesamt == 0 ? 0 : grundBesessen / grundGesamt;
  bool get komplett => grundGesamt > 0 && grundBesessen >= grundGesamt;
  bool get angefangen => grundBesessen > 0 || altBesessen > 0;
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
  /// Foil-Karten zaehlen als die Karte selbst - ein Set sammelt man einmal.
  ///
  /// Sortierung: angefangene Sets nach Fortschritt, danach die uebrigen nach Code - bei den
  /// anderen Spielen neueste zuerst, wie im Katalog.
  static List<SetFortschritt> berechnen({
    required List<OpCard> katalog,
    required Set<String> besessen,
    required double Function(OpCard card) preisVon,
    Map<String, SetInfo> infos = const {},
  }) {
    final hatIds = {
      for (final id in besessen)
        id.endsWith(foilEndung) ? id.substring(0, id.length - foilEndung.length) : id,
    };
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
      var kosten = 0.0;
      final fehlend = <OpCard>[];

      for (final karte in eintrag.value) {
        final hat = hatIds.contains(karte.id);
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
        offen: fehlend,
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
