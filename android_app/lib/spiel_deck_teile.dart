import 'package:flutter/material.dart';

import 'card_model.dart';
import 'cardmarket_link.dart';
import 'deck_details.dart';
import 'deck_model.dart';
import 'druck_karte.dart';
import 'my_decks.dart';
import 'spiel.dart';
import 'spiel_decks.dart';
import 'spiel_meta.dart';
import 'widgets.dart';

/// Ein fremdes Deck unter "Meine Decks" ablegen und oeffnen.
typedef DeckUebernahme = void Function(
  String name,
  String? format,
  ({String? leaderId, String? partnerId, Map<String, int> karten}) vorlage,
);

/// Was der Reiter "Decks" der Spiele mit eigenem Katalog von aussen braucht.
class SpielDeckUmgebung {
  final SpielKatalog katalog;
  final MeineDecks decks;

  /// Exemplare einer Spielkarte in der Sammlung, alle Ausgaben zusammen.
  final int Function(OpCard k) besitz;

  /// Aendert sich, wenn sich Sammlung, Preise oder Katalog aendern - fuer Zwischenspeicher.
  final int besitzStand;
  final double Function(OpCard k) preisVon;
  final void Function(Map<String, int> karten) aufWunschliste;
  final SpielMeta? meta;
  final List<Precon>? precons;
  final bool laedt;
  final VoidCallback onAktualisieren;

  const SpielDeckUmgebung({
    required this.katalog,
    required this.decks,
    required this.besitz,
    required this.besitzStand,
    required this.preisVon,
    required this.aufWunschliste,
    this.meta,
    this.precons,
    this.laedt = false,
    required this.onAktualisieren,
  });

  Spiel get spiel => katalog.spiel;

  double wert(ListenAbgleich liste) => liste.hauptdeck.fold(0, (s, e) => s + e.anzahl * preisVon(e.karte));

  /// Preis der guenstigsten Ausgabe einer Karte, 0 ohne Preis. Zum Spielen reicht jede.
  double guenstigste(DruckKarte k) {
    var min = 0.0;
    for (final d in spiel.vieleAusgaben ? k.karte.drucke : [k]) {
      final p = preisVon(d);
      if (p > 0 && (min == 0 || p < min)) min = p;
    }
    return min;
  }

  double fehlWert(Map<String, int> fehlend) {
    var summe = 0.0;
    fehlend.forEach((id, n) {
      final k = katalog.karte(id);
      if (k != null) summe += n * guenstigste(k);
    });
    return summe;
  }
}

/// Farben als Punkte, mit den Namen fuer Vorleseprogramme.
class SpielFarbPunkte extends StatelessWidget {
  final Spiel spiel;
  final List<String> farben;
  const SpielFarbPunkte(this.spiel, this.farben, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: farben.map(spiel.farbName).join(' und '),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in farben)
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: spiel.farbWerte[f] ?? kChip,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF6B7280), width: 0.8),
                ),
              ),
          ],
        ),
      );
}

/// Ueberschrift in einem Blatt.
class BlattAbschnitt extends StatelessWidget {
  final String text;
  const BlattAbschnitt(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
      );
}

/// Eine Deckliste als Zeile: Bild, Name, Herkunft und was davon in der Sammlung liegt.
class SpielDeckKachel extends StatelessWidget {
  final SpielDeckUmgebung umgebung;
  final DruckKarte? bild;
  final String titel;
  final String unten;

  /// Eigene Siegquote. Steht fuer sich, damit ein langer Text in [unten] sie nicht verdraengt.
  final String? bilanz;
  final ListenAbgleich liste;
  final Widget? hinten;
  final VoidCallback onTap;

  const SpielDeckKachel({
    super.key,
    required this.umgebung,
    this.bild,
    required this.titel,
    required this.unten,
    this.bilanz,
    required this.liste,
    this.hinten,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final b = liste.besitz(umgebung.besitz);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: kRow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                leaderBild(bild, 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 2),
                      Text(unten,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: kDim, fontSize: 11.5)),
                      if (bilanz != null) Text(bilanz!, style: const TextStyle(color: kDim, fontSize: 11.5)),
                      const SizedBox(height: 6),
                      BesitzBalken(
                        besitz: DeckCoverage(b.hat, b.braucht),
                        text: 'du hast ${b.hat} von ${b.braucht} Karten',
                      ),
                    ],
                  ),
                ),
                if (hinten != null) ...[const SizedBox(width: 10), hinten!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Deckliste mit Abgleich gegen die Sammlung - Turnierdeck oder Precon.
Future<void> zeigeSpielDeck(
  BuildContext context,
  SpielDeckUmgebung u, {
  required String name,
  required String unten,
  required ListenAbgleich liste,
  required String? format,
  required DeckUebernahme uebernehmen,
  List<Widget> zusatz = const [],
  ({String name, String url})? link,
}) {
  final b = liste.besitz(u.besitz);
  final fehlt = b.braucht - b.hat;
  final fehlend = b.fehlend.values.fold(0, (s, n) => s + n);
  final wert = u.wert(liste), fehlWert = u.fehlWert(b.fehlend);
  final gameChanger = u.spiel.id != 'mtg'
      ? const <DruckKarte>[]
      : [for (final e in liste.hauptdeck) if (e.karte.karte.hat(Merkmal.gameChanger)) e.karte];
  return zeigeListenBlatt(
    context,
    (ctx) => [
      Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19)),
      if (unten.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(unten, style: const TextStyle(color: kDim, fontSize: 12, height: 1.4)),
      ],
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${b.hat} von ${b.braucht} Karten',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  Text(fehlt == 0 ? 'Du hast alles!' : esFehlen(fehlt),
                      style: TextStyle(color: fehlt == 0 ? kOk : kDim, fontSize: 12)),
                  if (wert > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Wert ${formatEuro(wert)}'
                        '${fehlWert > 0 ? '\nFehlende Karten ab ${formatEuro(fehlWert)}' : ''}',
                        style: const TextStyle(fontSize: 12, color: kDim, height: 1.4),
                      ),
                    ),
                ],
              ),
            ),
            Text(b.braucht == 0 ? '–' : '${(b.hat * 100 / b.braucht).floor()} %',
                style: TextStyle(color: fehlt == 0 ? kOk : kGold, fontWeight: FontWeight.bold, fontSize: 20)),
          ],
        ),
      ),
      ...zusatz,
      if (gameChanger.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            '${gameChanger.length} Game Changer (mindestens Bracket ${gameChanger.length > 3 ? 4 : 3}): '
            '${gameChanger.map((k) => k.name).join(', ')}',
            style: const TextStyle(fontSize: 12, color: kGold, height: 1.4),
          ),
        ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: () => uebernehmen(name, format, liste.alsVorlage()),
          icon: const Icon(Icons.copy_all_outlined, size: 18),
          label: const Text('Als eigenes Deck übernehmen'),
        ),
      ),
      if (fehlend > 0) ...[
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => u.aufWunschliste(b.fehlend),
            icon: const Icon(Icons.star_border, size: 18),
            label: Text('$fehlend fehlende Karten auf die Wunschliste'),
          ),
        ),
      ],
      if (link != null) ...[
        const SizedBox(height: 4),
        Center(
          child: TextButton.icon(
            onPressed: () => seiteOeffnen(ctx, link.url, name: link.name),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: Text(link.name),
          ),
        ),
      ],
      if (liste.kommandeure.isNotEmpty) ...[
        BlattAbschnitt(liste.kommandeure.length == 1 ? 'Commander' : 'Commander (${liste.kommandeure.length})'),
        for (final k in liste.kommandeure) _kartenZeile(ctx, u, k, 1),
      ],
      ..._gruppen(ctx, u, liste.karten),
      if (liste.seite.isNotEmpty) ...[
        BlattAbschnitt('Sideboard (${liste.seite.fold(0, (s, e) => s + e.anzahl)})'),
        for (final e in liste.seite) _kartenZeile(ctx, u, e.karte, e.anzahl),
      ],
      if (liste.unbekannt.isNotEmpty) ...[
        const BlattAbschnitt('Nicht im Katalog'),
        Text(liste.unbekannt.map((l) => '${l.anzahl}× ${l.karte}').join('\n'),
            style: const TextStyle(fontSize: 12.5, color: kDim, height: 1.5)),
      ],
    ],
  );
}

/// Karten nach Art gruppiert, in der Reihenfolge des Spiels.
Map<String, List<({DruckKarte karte, int anzahl})>> nachArt(Spiel spiel, Iterable<({DruckKarte karte, int anzahl})> karten) {
  final jeArt = {for (final t in spiel.typNamen.keys) t: <({DruckKarte karte, int anzahl})>[]};
  for (final e in karten) {
    (jeArt[e.karte.karte.art] ??= []).add(e);
  }
  jeArt.removeWhere((_, l) => l.isEmpty);
  for (final l in jeArt.values) {
    l.sort((a, b) {
      final c = a.karte.karte.kosten.compareTo(b.karte.karte.kosten);
      return c != 0 ? c : a.karte.name.compareTo(b.karte.name);
    });
  }
  return jeArt;
}

List<Widget> _gruppen(BuildContext context, SpielDeckUmgebung u, List<({DruckKarte karte, int anzahl})> karten) => [
      for (final MapEntry(key: art, value: liste) in nachArt(u.spiel, karten).entries) ...[
        BlattAbschnitt('${u.spiel.typName(art)} (${liste.fold(0, (s, e) => s + e.anzahl)})'),
        for (final e in liste) _kartenZeile(context, u, e.karte, e.anzahl),
      ],
    ];

Widget _kartenZeile(BuildContext context, SpielDeckUmgebung u, DruckKarte k, int anzahl) {
  final hat = u.besitz(k), genug = hat >= anzahl;
  final preis = u.guenstigste(k);
  return Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        GestureDetector(onTap: () => FullScreenCard.show(context, k), child: CardImage(card: k, width: 34)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              Text([k.nameDe ?? k.kurzzeile, if (preis > 0) 'ab ${formatEuro(preis)}'].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, color: kDim)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text('${hat > anzahl ? anzahl : hat}/$anzahl',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: genug ? kOk : (hat > 0 ? kGold : kDim),
            )),
        const SizedBox(width: 8),
        Icon(genug ? Icons.check_circle : Icons.radio_button_unchecked, size: 17, color: genug ? kOk : kChip),
      ],
    ),
  );
}
