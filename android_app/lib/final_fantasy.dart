import 'druck_karte.dart';

/// Eine gelesene Nummer. [selten]: Der Buchstabe dahinter ist die Seltenheit dieser Karte.
/// [hinten]: Sie steht hinter einem Schraegstrich, also ist die Karte ein Nachdruck.
typedef FfNummer = ({DruckKarte druck, bool selten, bool hinten});

/// Kartennummern von Final Fantasy, wie sie unten auf der Karte und in Listen stehen:
/// "30-076L", bei Nachdrucken "Re-137C/16-099C", bei Promos "PR-012/3-045H" - vorn die Nummer
/// des Drucks, hinten die der Karte.
class FfNummern {
  static final _re = RegExp(
    r'(?<![A-Z0-9])(RE|R3|PR|W[\dOIL]{2}|[ABC]|[\dOIL]{1,2})\s?[-–—_]{1,2}\s?([\dOIL]{3})\s?([A-Z1|])?(?![A-Z0-9])',
  );
  static final _davorRe = RegExp(r'/\s?$');

  static String _ziffern(String s) => s.replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');

  /// Alle Nummern im Text, die es im Katalog gibt, in Lesefolge.
  static List<FfNummer> lesen(String text, SpielKatalog katalog) {
    final gross = text.toUpperCase();
    final aus = <FfNummer>[];
    for (final m in _re.allMatches(gross)) {
      final kopf = m.group(1)!;
      final code = switch (kopf) {
        'RE' || 'R3' => 'RE',
        'PR' || 'A' || 'B' || 'C' => kopf,
        _ when kopf.startsWith('W') => 'W${_ziffern(kopf.substring(1))}',
        _ => '${int.parse(_ziffern(kopf))}',
      };
      final druck = katalog.jeCode[code]?.nummer(_ziffern(m.group(2)!));
      if (druck == null) continue;
      final buchstabe = m.group(3);
      final erwartet = druck.rarity.isEmpty ? '' : druck.rarity[0].toUpperCase();
      aus.add((
        druck: druck,
        selten: buchstabe != null && (buchstabe == erwartet || (erwartet == 'L' && 'I1|'.contains(buchstabe))),
        hinten: _davorRe.hasMatch(gross.substring(0, m.start)),
      ));
    }
    return aus;
  }

  /// Die Karte zu einer Zeile aus einer Liste, "3 Cloud (1-182L)" oder "Auron (30-001) Full Art".
  static DruckKarte? finde(String text, SpielKatalog katalog) {
    final druck = lesen(text, katalog).firstOrNull?.druck;
    if (druck == null || !text.toLowerCase().contains('full art')) return druck;
    return druck.set.karten
            .where((k) => k.baseId == druck.baseId && (k.motiv?.contains('Full Art') ?? false))
            .firstOrNull ??
        druck;
  }
}
