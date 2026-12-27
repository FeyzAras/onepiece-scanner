import 'angaben.dart';
import 'card_matcher.dart';
import 'druck_karte.dart' show ohneKlammern;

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
///
/// Alle Fristen gelten doppelt: nach der Uhr und nach ausgewerteten Bildern. Auf einem schnellen
/// Handy entscheidet die Uhr. Auf einem langsamen, das fuer ein Bild Sekunden braucht, waere jede
/// Lesung schon verfallen, bevor die naechste kommt - der Scanner stuende ewig bei "Prüfe …".
///
/// Viele Karten heissen gleich (jeder Cloud, jedes Pikachu). War nur der Name lesbar, raet der
/// Abgleich eine davon. Solche Lesungen ([MatchResult.sicher] false) gelten deshalb fuer jede
/// Karte dieses Namens - sonst hielte der Scanner die liegende Karte fuer eine neue.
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

  /// So viele Bilder darf eine aufgenommene Karte uebersehen werden und gilt doch als da.
  static const ausDemBildBilder = 1;

  /// So lange zaehlt eine Lesung mit, gemessen an der einzelnen Lesung, nicht an der ersten.
  final Duration gueltig;

  /// Und in jedem Fall ueber so viele Bilder.
  static const gueltigBilder = 3;

  ScanAblauf({required bool vieleAusgaben}) : gueltig = Duration(seconds: vieleAusgaben ? 8 : 4);

  /// Lesungen je Karte ([MatchResult.schluessel]).
  final Map<String, List<({MatchResult treffer, DateTime zeit, int bild})>> _offen = {};

  /// Zahl der ausgewerteten Bilder.
  int _bild = 0;

  MatchResult? _aufgenommen;
  DateTime _aufgenommenUm = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _gesehenUm = DateTime.fromMillisecondsSinceEpoch(0);
  int _gesehenBild = _lange;
  static const _lange = -1000;

  String? _aktuell;

  /// Der Treffer, der gerade geprueft wird, wie oft er gelesen wurde und wie oft es noetig ist.
  /// Null, sobald die Karte nicht mehr zu sehen ist.
  ({MatchResult treffer, int anzahl, int noetig})? pruefling(DateTime jetzt) {
    final liste = _offen[_aktuell];
    if (liste == null || liste.isEmpty) return null;
    if (jetzt.difference(liste.last.zeit) >= ausDemBild && _bild - liste.last.bild > ausDemBildBilder) return null;
    return (treffer: _bester(liste)!, anzahl: liste.length, noetig: _noetig(liste));
  }

  /// Liegt die zuletzt aufgenommene Karte noch vor der Kamera?
  bool liegtNoch(DateTime jetzt) =>
      _aufgenommen != null && (jetzt.difference(_gesehenUm) < ausDemBild || _bild - _gesehenBild <= ausDemBildBilder);

  /// Vergisst angefangene Lesungen - vor und nach einer Pause darf nichts zusammenzaehlen.
  void verwerfen() {
    _offen.clear();
    _aktuell = null;
    // In der Pause kamen keine Bilder; ob die Karte noch liegt, sagt nur noch die Uhr
    _gesehenBild = _lange;
  }

  /// Ein Bild ohne erkannte Karte. War wenigstens ein [name] zu lesen und ist es der der zuletzt
  /// aufgenommenen Karte, liegt sie noch da.
  void nichtsGelesen({String? name, DateTime? jetzt}) {
    _bild++;
    final a = _aufgenommen;
    if (name == null || jetzt == null || a == null || !liegtNoch(jetzt) || _name(name) != _name(a.card.name)) return;
    _gesehenUm = jetzt;
    _gesehenBild = _bild;
  }

  static String _name(String name) => ohneKlammern(name).toLowerCase();

  /// Koennen beide Lesungen von derselben Karte stammen?
  static bool _gleiche(MatchResult a, MatchResult b) =>
      a.schluessel == b.schluessel || ((!a.sicher || !b.sicher) && _name(a.card.name) == _name(b.card.name));

  /// Eine Karte wurde gelesen. Bei [ScanStand.fertig] ist [treffer] die beste Lesung.
  ({ScanStand stand, MatchResult treffer}) gelesen(MatchResult r, DateTime jetzt) {
    _bild++;
    final vorige = _aufgenommen;
    if (vorige != null && _gleiche(r, vorige) && (jetzt.difference(_aufgenommenUm) < sperre || liegtNoch(jetzt))) {
      _gesehenUm = jetzt;
      _gesehenBild = _bild;
      return (stand: ScanStand.schonDa, treffer: r);
    }

    for (final l in _offen.values) {
      l.removeWhere((e) => jetzt.difference(e.zeit) > gueltig && _bild - e.bild > gueltigBilder);
    }
    _offen.removeWhere((_, l) => l.isEmpty);
    // Dazwischen einmal etwas anderes gelesen? Das setzt die Zaehlung nicht zurueck - sonst
    // kaeme eine Karte, bei der jedes dritte Bild danebenliegt, nie an
    final id = _zuordnen(r);
    final liste = _offen.putIfAbsent(id, () => [])..add((treffer: r, zeit: jetzt, bild: _bild));
    _aktuell = id;

    final bester = _bester(liste)!;
    final gleichauf = _offen.entries.any((e) => e.key != id && e.value.length >= liste.length);
    if (!_genug(id, liste) || gleichauf) return (stand: ScanStand.pruefe, treffer: bester);

    verwerfen();
    _aufgenommen = bester;
    _aufgenommenUm = _gesehenUm = jetzt;
    _gesehenBild = _bild;
    return (stand: ScanStand.fertig, treffer: _mitSprache(bester, liste));
  }

  /// Das Sprachkuerzel ist winzig und nicht auf jedem Bild lesbar - es zaehlt, was alle
  /// Lesungen zusammen sagen: sichere vor unsicheren, dann die haeufigste.
  static MatchResult _mitSprache(MatchResult bester, List<({MatchResult treffer, DateTime zeit, int bild})> liste) {
    final stimmen = <(Sprache, bool), int>{};
    for (final e in liste) {
      if (e.treffer.sprache case final s?) {
        final k = (s, e.treffer.spracheSicher);
        stimmen[k] = (stimmen[k] ?? 0) + (k.$2 ? 100 : 1);
      }
    }
    if (stimmen.isEmpty) return bester;
    final (sprache, sicher) = stimmen.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    return bester.mitSprache(sprache, sicher: sicher);
  }

  /// Unter welcher Karte eine Lesung zaehlt. Nur am Namen erkannte gehoeren zu der Karte dieses
  /// Namens, deren Nummer schon einmal lesbar war - egal, was zuerst kam.
  String _zuordnen(MatchResult r) {
    if (!r.sicher) {
      for (final e in _offen.entries) {
        if (e.value.any((x) => x.treffer.sicher && _gleiche(x.treffer, r))) return e.key;
      }
      return r.schluessel;
    }
    final id = r.schluessel;
    for (final k in _offen.keys.toList()) {
      if (k == id || !_offen[k]!.every((x) => !x.treffer.sicher && _gleiche(x.treffer, r))) continue;
      _offen.putIfAbsent(id, () => []).insertAll(0, _offen.remove(k)!);
    }
    return id;
  }

  /// Oft genug gelesen? Lesungen, die eine andere Karte desselben Namens meinten, zaehlen nur
  /// fuer die laengere Frist.
  static bool _genug(String id, List<({MatchResult treffer, DateTime zeit, int bild})> liste) =>
      liste.length >= lesungenUnsicher || liste.where((e) => e.treffer.schluessel == id).length >= _noetig(liste);

  static int _noetig(List<({MatchResult treffer, DateTime zeit, int bild})> liste) {
    if (!_bester(liste)!.sicher) return lesungenUnsicher;
    // Der Bildvergleich nannte verschiedene Motive derselben Nummer: noch einmal hinsehen
    final motive = {for (final e in liste) if (e.treffer.artwork == ArtworkPick.byImage) e.treffer.card.id};
    return motive.length > 1 ? lesungen + 1 : lesungen;
  }

  /// Die Lesung mit den meisten Punkten, eine mit Nummer vor jeder ohne. Bei Gleichstand das
  /// Motiv, das der Bildvergleich am haeufigsten nannte - "nicht zu entscheiden" zaehlt dabei
  /// nicht -, sonst das juengste.
  static MatchResult? _bester(List<({MatchResult treffer, DateTime zeit, int bild})> liste) {
    if (liste.isEmpty) return null;
    if (liste.any((e) => e.treffer.sicher)) liste = [for (final e in liste) if (e.treffer.sicher) e];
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
