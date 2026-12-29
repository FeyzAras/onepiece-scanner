import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'spiel.dart';

/// Eigene Reihenfolge der Kartenspiele auf der Startseite, und welche dort fehlen sollen.
///
/// Gilt nur fuer die Startseite. Sammlung, Sicherung und Preisalarm gehen weiter ueber
/// [Spiel.alle] - ein ausgeblendetes Spiel verliert nichts.
class SpieleOrdnung {
  static const _key = 'spiele_ordnung_v1';

  /// Alle Spiele in der eigenen Reihenfolge, auch die ausgeblendeten.
  final List<Spiel> spiele;
  final Set<String> _aus;

  const SpieleOrdnung._(this.spiele, this._aus);

  static const standard = SpieleOrdnung._(Spiel.alle, {});

  /// Aus Kennungen. Unbekannte fallen weg, ein Spiel, das noch nicht vorkommt (neu in der App),
  /// steht eingeblendet am Ende. Mindestens ein Spiel bleibt immer sichtbar.
  factory SpieleOrdnung.aus(Iterable<String> reihenfolge, Iterable<String> ausgeblendet) {
    final spiele = {for (final id in reihenfolge) ?Spiel.finde(id), ...Spiel.alle};
    final aus = {for (final id in ausgeblendet) ?Spiel.finde(id)?.id};
    return SpieleOrdnung._(List.unmodifiable(spiele), aus.length >= spiele.length ? const {} : aus);
  }

  bool istSichtbar(Spiel s) => !_aus.contains(s.id);

  List<Spiel> get sichtbar => [for (final s in spiele) if (istSichtbar(s)) s];

  int get anzahlAusgeblendet => _aus.length;

  /// Das Spiel, wenn nur eines eingeblendet ist - dann oeffnet die App es beim Start direkt.
  Spiel? get einziges => sichtbar.length == 1 ? sichtbar.single : null;

  /// [nach] ist der Platz, den das Spiel danach hat.
  SpieleOrdnung verschoben(int von, int nach) {
    final neu = [...spiele];
    neu.insert(nach, neu.removeAt(von));
    return SpieleOrdnung._(List.unmodifiable(neu), _aus);
  }

  /// Blendet ein Spiel ein oder aus. Das letzte sichtbare laesst sich nicht ausblenden.
  SpieleOrdnung mitSichtbarkeit(Spiel s, bool sichtbar) {
    if (!sichtbar && einziges == s) return this;
    return SpieleOrdnung._(spiele, sichtbar ? ({..._aus}..remove(s.id)) : {..._aus, s.id});
  }

  static Future<SpieleOrdnung> laden() async {
    try {
      final roh = (await SharedPreferences.getInstance()).getString(_key);
      if (roh == null) return standard;
      final j = jsonDecode(roh) as Map;
      return SpieleOrdnung.aus((j['reihenfolge'] as List).whereType<String>(), (j['aus'] as List).whereType<String>());
    } catch (_) {
      // Unlesbar: lieber alle Spiele zeigen als keines
      return standard;
    }
  }

  Future<void> speichern() async => (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({'reihenfolge': [for (final s in spiele) s.id], 'aus': _aus.toList()}),
      );
}
