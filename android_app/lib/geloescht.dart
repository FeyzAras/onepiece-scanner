import 'package:flutter/foundation.dart';

import 'collection_store.dart';

/// Verlauf der aus der Sammlung entfernten Karten.
///
/// Aufgenommen wird, was der Nutzer entfernt - einzeln, mehrere auf einmal oder mit einem
/// ganzen Ordner. Nicht aufgenommen: "Rückgängig" nach dem Aufnehmen von Hand (die Karte war
/// nie gewollt) und der Import mit "ersetzen" (der hat seine eigene Sicherung).
///
/// Gespeichert wird zusammen mit der Sammlung (CollectionState.deleted) - das Speichern loest
/// main.dart aus, weil sich mit dem Verlauf immer auch die Sammlung aendert.
class GeloeschteKarten extends ChangeNotifier {
  /// Mehr Eintraege bleiben nicht erhalten, die aeltesten fallen heraus. Der Verlauf liegt
  /// in derselben Datei wie die Sammlung und soll sie nicht aufblaehen.
  static const hoechstens = 10000;

  List<GeloeschteKarte> _karten = [];

  /// Zuletzt entfernte zuerst.
  List<GeloeschteKarte> get karten => List.unmodifiable(_karten);

  int get anzahl => _karten.length;
  bool get leer => _karten.isEmpty;

  /// Gespeicherten Stand uebernehmen.
  void laden(List<GeloeschteKarte> daten) {
    _karten = _gekuerzt([...daten]..sort((a, b) => b.geloeschtAm.compareTo(a.geloeschtAm)));
    notifyListeners();
  }

  /// Nimmt zusammen entfernte Karten auf und gibt ihre Eintraege zurueck (fuer "Rückgängig").
  ///
  /// Der Zeitpunkt ist die Klammer um eine Gruppe. Er ist deshalb nie gleich dem der vorigen
  /// Gruppe, auch wenn zweimal in derselben Millisekunde entfernt wird.
  List<GeloeschteKarte> aufnehmen(Iterable<StoredScan> scans, String Function(String folderId) ordnerName, {DateTime? jetzt}) {
    var am = DateTime.fromMillisecondsSinceEpoch((jetzt ?? DateTime.now()).millisecondsSinceEpoch);
    if (_karten.isNotEmpty && !am.isAfter(_karten.first.geloeschtAm)) {
      am = _karten.first.geloeschtAm.add(const Duration(milliseconds: 1));
    }
    final neu = [
      for (final s in scans) GeloeschteKarte(scan: s, ordnerName: ordnerName(s.folderId), geloeschtAm: am),
    ];
    if (neu.isEmpty) return neu;
    _karten = _gekuerzt([...neu, ..._karten]);
    notifyListeners();
    return neu;
  }

  /// Nimmt Eintraege heraus - sie werden wiederhergestellt oder endgueltig vergessen.
  void entnehmen(Iterable<GeloeschteKarte> weg) {
    final menge = Set<GeloeschteKarte>.identity()..addAll(weg);
    final vorher = _karten.length;
    _karten = _karten.where((k) => !menge.contains(k)).toList();
    if (_karten.length != vorher) notifyListeners();
  }

  void leeren() {
    if (_karten.isEmpty) return;
    _karten = [];
    notifyListeners();
  }

  /// Nach gemeinsamem Entfernen gruppiert, zuletzt entfernte Gruppe zuerst.
  List<List<GeloeschteKarte>> get gruppen {
    final ergebnis = <List<GeloeschteKarte>>[];
    for (final k in _karten) {
      if (ergebnis.isNotEmpty && ergebnis.last.first.geloeschtAm == k.geloeschtAm) {
        ergebnis.last.add(k);
      } else {
        ergebnis.add([k]);
      }
    }
    return ergebnis;
  }

  static List<GeloeschteKarte> _gekuerzt(List<GeloeschteKarte> l) => l.length <= hoechstens ? l : l.sublist(0, hoechstens);
}

/// Wohin wiederhergestellte Karten kommen: jede in ihre Ordner von damals, soweit es sie gibt.
///
/// Fehlen alle, zaehlt ihr eigentlicher: Er wird mit seinem Namen neu angelegt - es sei denn, es gibt
/// inzwischen einen gleichnamigen, dann kommen die Karten dort hinein. Nur ohne bekannten Namen
/// landen sie in [ausweichOrdner].
({List<StoredScan> scans, List<ScanFolder> ordner}) wiederherstellungsPlan(
  Iterable<GeloeschteKarte> karten,
  List<ScanFolder> ordner, {
  required String ausweichOrdner,
}) {
  final alle = [...ordner];
  final scans = <StoredScan>[];
  for (final k in karten) {
    final s = k.scan;
    final vorhanden = [for (final id in s.ordner) if (alle.any((f) => f.id == id)) id];
    if (vorhanden.isNotEmpty) {
      scans.add(s.inOrdnern(vorhanden));
      continue;
    }
    var ziel = s.folderId;
    final name = k.ordnerName.trim();
    final gleich = alle.where((f) => f.name.toLowerCase() == name.toLowerCase()).firstOrNull;
    if (name.isEmpty) {
      ziel = ausweichOrdner;
    } else if (gleich != null) {
      ziel = gleich.id;
    } else {
      alle.add(ScanFolder(id: ziel, name: name));
    }
    scans.add(s.inOrdnern([ziel]));
  }
  return (scans: scans, ordner: alle);
}

/// Setzt [neu] in eine neueste-zuerst-Liste ein, jede Karte an ihren zeitlichen Platz.
/// Die Reihenfolge der vorhandenen bleibt unberuehrt.
void nachZeitEinsetzen<T>(List<T> liste, Iterable<T> neu, DateTime Function(T) zeit) {
  // Erst ordnen, dann in einem Durchgang einsetzen - einzeln gesucht, dauert es bei Tausenden zu lange
  final offen = neu.indexed.toList()
    ..sort((a, b) {
      final z = zeit(b.$2).compareTo(zeit(a.$2));
      return z != 0 ? z : a.$1.compareTo(b.$1);
    });
  final alle = <T>[];
  var i = 0;
  for (final e in liste) {
    while (i < offen.length && zeit(e).isBefore(zeit(offen[i].$2))) {
      alle.add(offen[i++].$2);
    }
    alle.add(e);
  }
  liste
    ..clear()
    ..addAll(alle)
    ..addAll(offen.skip(i).map((n) => n.$2));
}
