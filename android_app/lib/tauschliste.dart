import 'angaben.dart';
import 'card_model.dart';
import 'collection_view.dart' show CollectionEntry;
import 'spiel.dart';
import 'widgets.dart';

/// Gleiche Karten der Tauschliste: gleicher Druck, gleiche Sprache, gleicher Zustand.
class TauschPosten {
  final List<CollectionEntry> exemplare;
  final double preis;

  /// Cardmarket-Ausgabe, wenn der Nutzer sie selbst gewaehlt hat - dann haengt der Preis an ihr.
  final String? ausgabe;

  const TauschPosten(this.exemplare, this.preis, [this.ausgabe]);

  TauschPosten nur(int anzahl) => TauschPosten(exemplare.take(anzahl).toList(), preis, ausgabe);

  OpCard get karte => exemplare.first.card;
  Angaben get angaben => exemplare.first.angaben;
  int get anzahl => exemplare.length;

  /// Bleibt gleich, wenn Exemplare dazukommen oder gehen.
  (String, Angaben) get schluessel => (karte.id, angaben);

  /// "OP01-016 · Parallele", "Magic 2011 · M11-149 · Foil"
  String get druck => [
        if (karte.spiel.vieleAusgaben) ?karte.produkt,
        karte.baseId,
        if (karte.motivName != 'Normal') karte.motivName,
        ?ausgabe,
      ].join(' · ');
}

/// Was der Nutzer zum Tauschen anbietet: die markierten Exemplare seiner Sammlung.
class Tauschliste {
  /// Wertvollste zuerst, danach nach Name.
  static List<TauschPosten> posten(
    Iterable<CollectionEntry> sammlung,
    double Function(OpCard karte) preisVon, {
    String? Function(OpCard karte)? ausgabeVon,
  }) {
    final je = <(String, Angaben), List<CollectionEntry>>{};
    for (final e in sammlung) {
      if (e.angaben.tausch) je.putIfAbsent((e.card.id, e.angaben), () => []).add(e);
    }
    return [
      for (final l in je.values) TauschPosten(l, preisVon(l.first.card), ausgabeVon?.call(l.first.card)),
    ]..sort((a, b) {
        final p = b.preis.compareTo(a.preis);
        return p != 0 ? p : a.karte.name.compareTo(b.karte.name);
      });
  }

  static int anzahl(Iterable<TauschPosten> posten) => posten.fold(0, (s, p) => s + p.anzahl);
  static double wert(Iterable<TauschPosten> posten) => posten.fold(0, (s, p) => s + p.preis * p.anzahl);

  /// Die Liste als Nachricht:
  ///
  ///     Tauschliste One Piece – 3 Karten, zusammen 2,40 €
  ///
  ///     2× Nami (OP01-016) · Deutsch · NM – je 0,80 €
  ///     1× Zoro (OP01-025 · Parallele) – 0,80 €
  ///
  ///     Preise: Cardmarket-Trend vom 27.12.2026
  static String alsText(List<TauschPosten> posten, {required Spiel spiel, String preisStand = ''}) {
    final karten = anzahl(posten), summe = wert(posten);
    final offen = posten.any((p) => p.preis <= 0);
    return [
      'Tauschliste ${spiel.kurz} – ${karten == 1 ? '1 Karte' : '$karten Karten'}'
          '${summe > 0 ? ', ${offen ? 'mindestens ' : (karten > 1 ? 'zusammen ' : '')}${formatEuro(summe)}' : ''}',
      '',
      for (final p in posten) _zeile(p),
      if (summe > 0) ...['', 'Preise: Cardmarket-Trend${preisStand.isEmpty ? '' : ' vom ${_datum(preisStand)}'}'],
    ].join('\n');
  }

  static String _zeile(TauschPosten p) {
    final k = p.karte, deutsch = p.angaben.sprache == Sprache.de ? k.nameDe : null;
    final name = deutsch == null || deutsch == k.name ? k.name : '$deutsch / ${k.name}';
    return '${p.anzahl}× $name (${p.druck})${p.angaben.kurz.isEmpty ? '' : ' · ${p.angaben.kurz}'}'
        ' – ${p.preis > 0 ? '${p.anzahl > 1 ? 'je ' : ''}${formatEuro(p.preis)}' : 'Preis offen'}';
  }

  /// "2026-12-27" -> "27.12.2026"
  static String _datum(String iso) {
    final m = RegExp(r'^(\d{4})-(\d\d)-(\d\d)').firstMatch(iso);
    return m == null ? iso : '${m[3]}.${m[2]}.${m[1]}';
  }
}
