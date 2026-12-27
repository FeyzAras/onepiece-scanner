import 'package:flutter/foundation.dart';

import 'widgets.dart' show formatEuro;

/// Zielpreis einer Karte: melden, wenn sie hoechstens [unterCent] oder mindestens [ueberCent]
/// kostet. Mindestens eine der beiden Grenzen ist gesetzt.
///
/// Geprueft wird im Hintergrund in Kotlin (PreisAlarmLogik.zielPruefen). Gemeldet wird der Schritt
/// ueber die Grenze, nicht jeden Tag, an dem der Preis dahinter liegt.
@immutable
class Zielpreis {
  final int? unterCent;
  final int? ueberCent;

  /// Preis, als das Ziel gesetzt wurde. War die Grenze da schon erreicht, ist das keine
  /// Neuigkeit mehr und wird nicht gemeldet.
  final int? abCent;

  const Zielpreis({this.unterCent, this.ueberCent, this.abCent}) : assert(unterCent != null || ueberCent != null);

  double? get unter => unterCent == null ? null : unterCent! / 100;
  double? get ueber => ueberCent == null ? null : ueberCent! / 100;

  /// Liegt [preis] heute schon jenseits einer Grenze?
  bool erreicht(double preis) {
    final cent = (preis * 100).round();
    if (cent <= 0) return false;
    return (unterCent != null && cent <= unterCent!) || (ueberCent != null && cent >= ueberCent!);
  }

  /// "höchstens 4,00 €", "mindestens 10,00 €" oder beides.
  String get text => [
        if (unter != null) 'höchstens ${formatEuro(unter!)}',
        if (ueber != null) 'mindestens ${formatEuro(ueber!)}',
      ].join(' oder ');

  Zielpreis mitBezug(double preis) => Zielpreis(
        unterCent: unterCent,
        ueberCent: ueberCent,
        abCent: preis > 0 ? (preis * 100).round() : null,
      );

  Map<String, int> toJson() => {'u': ?unterCent, 'o': ?ueberCent, 'ab': ?abCent};

  static Zielpreis? fromJson(Object? j) {
    if (j is! Map) return null;
    int? cent(String name) => switch (j[name]) {
          final num n when n >= 1 => n.toInt(),
          _ => null,
        };
    final u = cent('u'), o = cent('o');
    return u == null && o == null ? null : Zielpreis(unterCent: u, ueberCent: o, abCent: cent('ab'));
  }

  @override
  bool operator ==(Object other) =>
      other is Zielpreis && other.unterCent == unterCent && other.ueberCent == ueberCent && other.abCent == abCent;

  @override
  int get hashCode => Object.hash(unterCent, ueberCent, abCent);
}

/// Die Zielpreise eines Spiels, je Karten-ID. Gilt auch fuer Karten, die nicht in der Sammlung
/// liegen - gerade bei denen wartet man auf einen guten Preis.
///
/// Aufgebaut wie die Wunschliste: ein gemeinsames Modell fuer alle Ansichten, gespeichert ueber
/// [onAenderung], nie beim [laden].
class Zielpreise extends ChangeNotifier {
  Zielpreise({this.onAenderung});

  VoidCallback? onAenderung;

  Map<String, Zielpreis> _eintraege = {};

  Map<String, Zielpreis> get eintraege => Map.unmodifiable(_eintraege);
  Zielpreis? von(String cardId) => _eintraege[cardId];
  bool get leer => _eintraege.isEmpty;

  void laden(Map<String, Zielpreis> daten) {
    _eintraege = {...daten};
    notifyListeners();
  }

  /// Setzt den Zielpreis einer Karte, null entfernt ihn.
  void setzen(String cardId, Zielpreis? ziel) {
    if (_eintraege[cardId] == ziel) return;
    if (ziel == null) {
      _eintraege.remove(cardId);
    } else {
      _eintraege[cardId] = ziel;
    }
    notifyListeners();
    onAenderung?.call();
  }

  /// Fuer die Karte gilt ab jetzt der Preis einer anderen Cardmarket-Version. Der Sprung von
  /// 0,20 auf 74 € ist kein Preisanstieg und darf das Ziel nicht ausloesen.
  void neuerBezug(String cardId, double preis) {
    final ziel = _eintraege[cardId];
    if (ziel != null) setzen(cardId, ziel.mitBezug(preis));
  }
}
