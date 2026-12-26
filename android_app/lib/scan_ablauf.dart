import 'card_matcher.dart';

/// Was nach einem gelesenen Bild gilt.
enum ScanStand {
  /// Karte erkannt, aber noch nicht oft genug gelesen.
  pruefe,

  /// Gehoert jetzt in die Sammlung.
  fertig,

  /// Liegt nach der Aufnahme noch vor der Kamera.
  schonDa,
}

/// Entscheidet, wann eine gelesene Karte in die Sammlung geht: nicht beim ersten Lesen, denn
/// ein einzelner Lesefehler landete sonst in der Sammlung, und nicht zweimal, solange sie
/// liegen bleibt.
class ScanAblauf {
  /// So oft muss dieselbe Karte gelesen werden.
  static const lesungen = 2;

  /// Steht bei Magic & Co. nur die Karte fest, nicht ihre Ausgabe, sieht der Scanner laenger
  /// hin: In der Zeit wird die kleine Zeile unten oft doch noch lesbar.
  static const lesungenUnsicher = 4;

  /// Nach der Aufnahme mindestens so lange keine zweite.
  static const sperre = Duration(seconds: 5);

  /// Und erst wieder, wenn die Karte so lange nicht zu sehen war.
  static const ausDemBild = Duration(milliseconds: 2500);

  /// So lange zaehlt eine Lesung mit. Gemessen an der einzelnen Lesung, nicht an der ersten:
  /// Auf einem langsamen Handy dauert eine Auswertung ueber eine Sekunde, und vier davon
  /// passten sonst nie in das Zeitfenster.
  final Duration gueltig;

  ScanAblauf({required bool vieleAusgaben}) : gueltig = Duration(seconds: vieleAusgaben ? 8 : 4);

  /// Lesungen je Karte ([MatchResult.schluessel]).
  final Map<String, List<({MatchResult treffer, DateTime zeit})>> _offen = {};

  String? _aufgenommen;
  DateTime _aufgenommenUm = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _gesehenUm = DateTime.fromMillisecondsSinceEpoch(0);

  String? _aktuell;

  /// Der Treffer, der gerade geprueft wird, wie oft er gelesen wurde und wie oft es noetig ist.
  /// Null, sobald die Karte nicht mehr zu sehen ist.
  ({MatchResult treffer, int anzahl, int noetig})? pruefling(DateTime jetzt) {
    final liste = _offen[_aktuell];
    if (liste == null || liste.isEmpty || jetzt.difference(liste.last.zeit) >= ausDemBild) return null;
    return (treffer: _bester(liste)!, anzahl: liste.length, noetig: _noetig(liste));
  }

  /// Liegt die zuletzt aufgenommene Karte noch vor der Kamera?
  bool liegtNoch(DateTime jetzt) => _aufgenommen != null && jetzt.difference(_gesehenUm) < ausDemBild;

  /// Vergisst angefangene Lesungen - vor und nach einer Pause darf nichts zusammenzaehlen.
  void verwerfen() {
    _offen.clear();
    _aktuell = null;
  }

  /// Eine Karte wurde gelesen. Bei [ScanStand.fertig] ist [treffer] die beste Lesung.
  ({ScanStand stand, MatchResult treffer}) gelesen(MatchResult r, DateTime jetzt) {
    final id = r.schluessel;
    if (id == _aufgenommen && (jetzt.difference(_aufgenommenUm) < sperre || liegtNoch(jetzt))) {
      _gesehenUm = jetzt;
      return (stand: ScanStand.schonDa, treffer: r);
    }

    for (final l in _offen.values) {
      l.removeWhere((e) => jetzt.difference(e.zeit) > gueltig);
    }
    _offen.removeWhere((_, l) => l.isEmpty);
    // Dazwischen einmal etwas anderes gelesen? Das setzt die Zaehlung nicht zurueck - sonst
    // kaeme eine Karte, bei der jedes dritte Bild danebenliegt, nie an
    final liste = _offen.putIfAbsent(id, () => [])..add((treffer: r, zeit: jetzt));
    _aktuell = id;

    final bester = _bester(liste)!;
    final gleichauf = _offen.entries.any((e) => e.key != id && e.value.length >= liste.length);
    if (liste.length < _noetig(liste) || gleichauf) return (stand: ScanStand.pruefe, treffer: bester);

    verwerfen();
    _aufgenommen = id;
    _aufgenommenUm = _gesehenUm = jetzt;
    return (stand: ScanStand.fertig, treffer: bester);
  }

  static int _noetig(List<({MatchResult treffer, DateTime zeit})> liste) {
    if (!_bester(liste)!.sicher) return lesungenUnsicher;
    // Der Bildvergleich nannte verschiedene Motive derselben Nummer: noch einmal hinsehen
    final motive = {for (final e in liste) if (e.treffer.artwork == ArtworkPick.byImage) e.treffer.card.id};
    return motive.length > 1 ? lesungen + 1 : lesungen;
  }

  /// Die Lesung mit den meisten Punkten. Bei Gleichstand das Motiv, das der Bildvergleich am
  /// haeufigsten nannte - "nicht zu entscheiden" zaehlt dabei nicht -, sonst das juengste.
  static MatchResult? _bester(List<({MatchResult treffer, DateTime zeit})> liste) {
    if (liste.isEmpty) return null;
    var hoechste = liste.first.treffer.punkte;
    for (final e in liste) {
      if (e.treffer.punkte > hoechste) hoechste = e.treffer.punkte;
    }
    final gut = [for (final e in liste) if (e.treffer.punkte == hoechste) e.treffer];
    final amBild = [for (final t in gut) if (t.artwork == ArtworkPick.byImage) t];
    final wahl = amBild.isEmpty ? gut : amBild;
    var beste = wahl.last;
    var stimmen = 0;
    for (final t in wahl.reversed) {
      final n = wahl.where((x) => x.card.id == t.card.id).length;
      if (n > stimmen) {
        stimmen = n;
        beste = t;
      }
    }
    return beste;
  }
}
