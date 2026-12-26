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
  static const hoechstens = 1000;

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

/// Wohin wiederhergestellte Karten kommen: jede in ihren Ordner von damals.
///
/// Fehlt der Ordner, wird er mit seinem Namen neu angelegt - es sei denn, es gibt inzwischen
/// einen gleichnamigen, dann kommen die Karten dort hinein. Nur ohne bekannten Namen landen
/// sie in [ausweichOrdner].
({List<StoredScan> scans, List<ScanFolder> ordner}) wiederherstellungsPlan(
  Iterable<GeloeschteKarte> karten,
  List<ScanFolder> ordner, {
  required String ausweichOrdner,
}) {
  final alle = [...ordner];
  final scans = <StoredScan>[];
  for (final k in karten) {
    final s = k.scan;
    var ziel = s.folderId;
    if (!alle.any((f) => f.id == ziel)) {
      final name = k.ordnerName.trim();
      final gleich = alle.where((f) => f.name.toLowerCase() == name.toLowerCase()).firstOrNull;
      if (name.isEmpty) {
        ziel = ausweichOrdner;
      } else if (gleich != null) {
        ziel = gleich.id;
      } else {
        alle.add(ScanFolder(id: ziel, name: name));
      }
    }
    scans.add(StoredScan(cardId: s.cardId, folderId: ziel, how: s.how, at: s.at));
  }
  return (scans: scans, ordner: alle);
}

/// Setzt [neu] in eine neueste-zuerst-Liste ein, jede Karte an ihren zeitlichen Platz.
/// Die Reihenfolge der vorhandenen bleibt unberuehrt.
void nachZeitEinsetzen<T>(List<T> liste, Iterable<T> neu, DateTime Function(T) zeit) {
  for (final n in neu) {
    final platz = liste.indexWhere((e) => zeit(e).isBefore(zeit(n)));
    platz == -1 ? liste.add(n) : liste.insert(platz, n);
  }
}
