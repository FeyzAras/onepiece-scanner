import 'card_model.dart';
import 'price_history.dart';

/// Ab diesem Tag sind die gespeicherten Tagespreise englisch und je Motiv richtig
/// zugeordnet. Davor zeigte die App fuer OP05 bis OP16 und EB01 bis EB03 japanische bzw.
/// asiatische Preise (ENTWICKLUNG.md, Abschnitt 5). Ein Vergleich ueber diesen Tag hinweg
/// zeigte Spruenge, die es am Markt nie gab - deshalb wird nie davor verglichen.
const kPreiseVerlaesslichAb = '2026-11-24';

/// Wie sich der Preis einer Karte der Sammlung veraendert hat.
class PreisAenderung {
  final OpCard karte;

  /// Exemplare in der Sammlung.
  final int anzahl;

  /// Einzelpreis am Vergleichstag und heute, in Euro.
  final double vorher;
  final double jetzt;

  /// Datum des Vergleichsstands (ISO).
  final String seit;

  const PreisAenderung({
    required this.karte,
    required this.anzahl,
    required this.vorher,
    required this.jetzt,
    required this.seit,
  });

  double get differenz => jetzt - vorher;

  /// Veraenderung in Prozent, bezogen auf den alten Preis.
  double get prozent => vorher > 0 ? differenz / vorher * 100 : 0;

  /// Was sich der Wert aller Exemplare zusammen veraendert hat.
  double get differenzGesamt => differenz * anzahl;

  /// Auf den Cent genau unveraendert.
  bool get gleich => (differenz * 100).round() == 0;
}

enum Richtung { alle, gestiegen, gefallen }

extension RichtungLabel on Richtung {
  String get label => switch (this) {
        Richtung.alle => 'Alle',
        Richtung.gestiegen => 'Gestiegen',
        Richtung.gefallen => 'Gefallen',
      };
}

enum AenderungsSortierung { betrag, prozent, gesamt, preis, name }

extension AenderungsSortierungLabel on AenderungsSortierung {
  String get label => switch (this) {
        AenderungsSortierung.betrag => 'Größte Änderung je Karte (€)',
        AenderungsSortierung.prozent => 'Größte Änderung in %',
        AenderungsSortierung.gesamt => 'Größte Änderung für alle Exemplare',
        AenderungsSortierung.preis => 'Heutiger Preis, teuerste zuerst',
        AenderungsSortierung.name => 'Name',
      };

  String get kurz => switch (this) {
        AenderungsSortierung.betrag => 'Änderung €',
        AenderungsSortierung.prozent => 'Änderung %',
        AenderungsSortierung.gesamt => 'Gesamt',
        AenderungsSortierung.preis => 'Preis',
        AenderungsSortierung.name => 'Name',
      };
}

/// Eingrenzung der Liste - Spannen so, wie der Nutzer sie eintippt.
class AenderungsFilter {
  final Richtung richtung;

  /// Spanne fuer die Aenderung je Karte in Euro, mit Vorzeichen (z.B. von 1 bis 10, oder
  /// von -5 bis -0,5). Null = offen.
  final double? aenderungVon;
  final double? aenderungBis;

  /// Spanne fuer den heutigen Einzelpreis in Euro.
  final double? preisVon;
  final double? preisBis;

  /// Nur Aenderungen ab diesem Betrag je Karte, egal in welche Richtung ("auffaellig").
  final double? mindestens;

  /// Unveraenderte Karten mit anzeigen.
  final bool unveraenderte;

  const AenderungsFilter({
    this.richtung = Richtung.alle,
    this.aenderungVon,
    this.aenderungBis,
    this.preisVon,
    this.preisBis,
    this.mindestens,
    this.unveraenderte = false,
  });

  bool get spanneGesetzt => aenderungVon != null || aenderungBis != null || preisVon != null || preisBis != null;

  AenderungsFilter mit({
    Richtung? richtung,
    double? mindestens,
    bool mindestensLoeschen = false,
    bool spannenLoeschen = false,
  }) =>
      AenderungsFilter(
        richtung: richtung ?? this.richtung,
        aenderungVon: spannenLoeschen ? null : aenderungVon,
        aenderungBis: spannenLoeschen ? null : aenderungBis,
        preisVon: spannenLoeschen ? null : preisVon,
        preisBis: spannenLoeschen ? null : preisBis,
        mindestens: mindestensLoeschen ? null : (mindestens ?? this.mindestens),
        unveraenderte: unveraenderte,
      );

  bool passt(PreisAenderung a) {
    final d = (a.differenz * 100).round();
    if (!unveraenderte && d == 0) return false;
    if (richtung == Richtung.gestiegen && d <= 0) return false;
    if (richtung == Richtung.gefallen && d >= 0) return false;
    if (mindestens != null && d.abs() < (mindestens! * 100).round()) return false;
    if (aenderungVon != null && d < (aenderungVon! * 100).round()) return false;
    if (aenderungBis != null && d > (aenderungBis! * 100).round()) return false;
    final p = (a.jetzt * 100).round();
    if (preisVon != null && p < (preisVon! * 100).round()) return false;
    if (preisBis != null && p > (preisBis! * 100).round()) return false;
    return true;
  }
}

/// Ergebnis einer Berechnung.
class AenderungsBericht {
  final List<PreisAenderung> aenderungen;

  /// Neuester Preisstand (ISO), auf den sich "heute" bezieht.
  final String? bis;

  /// Vergleichstag, wie angefragt (ISO) - einzelne Karten koennen aelter sein, wenn an dem
  /// Tag kein Preis da war.
  final String? seit;

  /// true, wenn der Zeitraum am [kPreiseVerlaesslichAb] gekappt wurde.
  final bool gekappt;

  /// Karten ohne Preis am Vergleichstag oder heute (etwa neu erschienen).
  final int ohneVergleich;

  const AenderungsBericht({
    required this.aenderungen,
    this.bis,
    this.seit,
    this.gekappt = false,
    this.ohneVergleich = 0,
  });

  static const leer = AenderungsBericht(aenderungen: []);

  /// Wertaenderung aller beruecksichtigten Exemplare zusammen.
  double get summe => aenderungen.fold(0.0, (s, a) => s + a.differenzGesamt);

  /// Wert dieser Exemplare am Vergleichstag.
  double get wertVorher => aenderungen.fold(0.0, (s, a) => s + a.vorher * a.anzahl);

  int get gestiegen => aenderungen.where((a) => (a.differenz * 100).round() > 0).length;
  int get gefallen => aenderungen.where((a) => (a.differenz * 100).round() < 0).length;
}

class PreisAenderungen {
  /// Rechnet die Aenderungen der Karten in [bestand] (Karte -> Exemplare) ueber [tage] Tage.
  ///
  /// "Heute" ist der neueste Tag im Verlauf, der Vergleichstag liegt [tage] Tage davor - aber
  /// nie vor [fruehestens]. Fehlt an einem Tag ein Preis, gilt der letzte davor (bis
  /// [fruehestens] zurueck); fehlt der heutige, faellt die Karte heraus.
  ///
  /// Grundlage ist der Verlauf der automatisch zugeordneten Version. Karten, fuer die der
  /// Nutzer eine andere Version gewaehlt hat, gehoeren deshalb nicht in [bestand].
  static AenderungsBericht berechnen({
    required Map<OpCard, int> bestand,
    required Map<String, SetHistory> historien,
    required int tage,
    String fruehestens = kPreiseVerlaesslichAb,
  }) {
    String? bis;
    for (final h in historien.values) {
      if (h.dates.isEmpty) continue;
      if (bis == null || h.dates.last.compareTo(bis) > 0) bis = h.dates.last;
    }
    if (bis == null || bestand.isEmpty) return AenderungsBericht.leer;

    final ziel = _iso(DateTime.parse(bis).subtract(Duration(days: tage)));
    final gekappt = ziel.compareTo(fruehestens) < 0;
    final seit = gekappt ? fruehestens : ziel;

    final liste = <PreisAenderung>[];
    var ohne = 0;
    for (final e in bestand.entries) {
      final karte = e.key;
      final h = historien[karte.id.split('-').first];
      final reihe = h?.prices[karte.id];
      if (h == null || reihe == null || h.dates.isEmpty) {
        ohne++;
        continue;
      }
      final jetzt = reihe.last;
      // Nur, wenn der Verlauf dieses Sets bis heute reicht - sonst waere "heute" ein alter Wert
      if (jetzt == null || h.dates.last != bis) {
        ohne++;
        continue;
      }
      int? vorher;
      String? vorherTag;
      for (var i = h.dates.length - 1; i >= 0; i--) {
        final tag = h.dates[i];
        if (tag.compareTo(seit) > 0) continue;
        if (tag.compareTo(fruehestens) < 0) break;
        final cent = reihe[i];
        if (cent != null) {
          vorher = cent;
          vorherTag = tag;
          break;
        }
      }
      if (vorher == null || vorherTag == null || vorherTag == bis) {
        ohne++;
        continue;
      }
      liste.add(PreisAenderung(
        karte: karte,
        anzahl: e.value,
        vorher: vorher / 100,
        jetzt: jetzt / 100,
        seit: vorherTag,
      ));
    }

    return AenderungsBericht(aenderungen: liste, bis: bis, seit: seit, gekappt: gekappt, ohneVergleich: ohne);
  }

  /// Filtert und sortiert. Bei "Alle" Richtungen zaehlt der Betrag der Aenderung, damit
  /// starke Verluste genauso oben stehen wie starke Gewinne.
  static List<PreisAenderung> auswaehlen(
    List<PreisAenderung> liste,
    AenderungsFilter filter,
    AenderungsSortierung sortierung,
  ) {
    final treffer = liste.where(filter.passt).toList();
    double schluessel(PreisAenderung a) {
      final wert = switch (sortierung) {
        AenderungsSortierung.betrag => a.differenz,
        AenderungsSortierung.prozent => a.prozent,
        AenderungsSortierung.gesamt => a.differenzGesamt,
        AenderungsSortierung.preis => a.jetzt,
        AenderungsSortierung.name => 0.0,
      };
      if (sortierung == AenderungsSortierung.preis) return wert;
      return switch (filter.richtung) {
        Richtung.alle => wert.abs(),
        Richtung.gestiegen => wert,
        Richtung.gefallen => -wert,
      };
    }

    if (sortierung == AenderungsSortierung.name) {
      treffer.sort((a, b) {
        final c = a.karte.name.toLowerCase().compareTo(b.karte.name.toLowerCase());
        return c != 0 ? c : a.karte.id.compareTo(b.karte.id);
      });
    } else {
      treffer.sort((a, b) {
        final c = schluessel(b).compareTo(schluessel(a));
        return c != 0 ? c : a.karte.id.compareTo(b.karte.id);
      });
    }
    return treffer;
  }

  static String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
