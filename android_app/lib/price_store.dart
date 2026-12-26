import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'netz_datei.dart';

/// Tagesaktuelle Preise, die die App beim Start aus dem Projekt-Repository nachlaedt.
///
/// Warum nicht einfach die Preise im Kartenkatalog der App? Der Katalog ist rund 3 MB gross
/// und aendert sich selten, die Preise aendern sich taeglich. Getrennt geladen heisst:
/// rund 150 KB pro Tag statt einer neuen App-Version bei jeder Preisaenderung.
///
/// Faellt der Abruf aus (kein Netz), gelten die zuletzt geladenen Preise, und davor die
/// im Katalog mitgelieferten. Es ist also immer ein Preis da, nur eventuell ein aelterer.
class LivePrices {
  /// Preis je Karten-ID (normale Version und Alt-Art getrennt).
  final Map<String, double> byCardId;

  /// Alle Cardmarket-Versionen je Kartennummer, aufsteigend. Noetig, damit eine vom
  /// Nutzer gewaehlte Version auch nach einer Preisaktualisierung noch dieselbe bleibt.
  final Map<String, List<double>> optionsByBaseId;

  /// Stand der Cardmarket-Daten (Datum).
  final String asOf;

  const LivePrices({required this.byCardId, required this.optionsByBaseId, required this.asOf});

  bool get isEmpty => byCardId.isEmpty;

  static LivePrices? parse(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final prices = <String, double>{};
      (map['prices'] as Map<String, dynamic>? ?? {}).forEach((key, value) {
        final amount = (value as num?)?.toDouble();
        if (amount != null && amount > 0) prices[key] = amount;
      });
      if (prices.isEmpty) return null;

      final options = <String, List<double>>{};
      (map['options'] as Map<String, dynamic>? ?? {}).forEach((key, value) {
        final list = (value as List?)?.map((e) => (e as num).toDouble()).toList();
        if (list != null && list.length > 1) options[key] = list;
      });

      return LivePrices(
        byCardId: prices,
        optionsByBaseId: options,
        asOf: (map['asOf'] ?? '') as String,
      );
    } catch (_) {
      return null;
    }
  }
}

class PriceStore extends NetzDatei<LivePrices> {
  static const remoteUrl = 'https://raw.githubusercontent.com/FeyzAras/onepiece-scanner/master/docs/data/prices.json';

  PriceStore({super.url = remoteUrl, super.ordner}) : super(name: 'prices.json', parse: LivePrices.parse);

  /// Bis v0.18 lagen Preise und Decklisten in den Einstellungen - ueber 2 MB, die bei jedem
  /// Start gelesen und bei jedem Speichern der Sammlung neu geschrieben wurden.
  static Future<void> altenZwischenspeicherLeeren() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in const ['prices_cache_v1', 'decks_cache_v1']) {
      if (prefs.containsKey(k)) await prefs.remove(k);
    }
  }
}
