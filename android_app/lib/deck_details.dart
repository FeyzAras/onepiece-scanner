import 'package:flutter/material.dart';

import 'card_model.dart';
import 'deck_model.dart';
import 'widgets.dart';

/// Was die Deck-Anzeigen ausser dem Deck selbst brauchen.
class DeckKontext {
  /// Exemplare je Kartennummer in der Sammlung, Artwork egal.
  final int Function(String baseId) besitz;
  final OpCard? Function(String baseId) karteVon;

  /// Fehlende Karten vormerken. Null = kein Knopf.
  final void Function(Map<String, int> karten)? aufWunschliste;

  /// Kopie unter "Meine Decks" anlegen. Null = kein Knopf.
  final void Function(Deck deck)? alsEigenesDeck;

  const DeckKontext({required this.besitz, required this.karteVon, this.aufWunschliste, this.alsEigenesDeck});

  /// Was zum Deck fehlt, als Wunschliste: je Nummer die Differenz zwischen Bedarf und
  /// Besitz. Eingetragen wird die Normalversion - zum Spielen ist das Artwork egal, und
  /// eine gescannte Alt-Art hakt den Wunsch trotzdem ab.
  Map<String, int> fehlende(Deck deck) {
    final ergebnis = <String, int>{};
    for (final c in deck.cards) {
      final fehlt = c.qty - besitz(c.id);
      if (fehlt <= 0) continue;
      final karte = karteVon(c.id);
      if (karte == null) continue;
      ergebnis[karte.id] = fehlt;
    }
    return ergebnis;
  }
}

/// Balken "34 von 51 Karten".
class BesitzBalken extends StatelessWidget {
  final DeckCoverage besitz;
  final String text;

  const BesitzBalken({super.key, required this.besitz, required this.text});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: besitz.ratio.clamp(0, 1),
              minHeight: 5,
              backgroundColor: kChip,
              valueColor: AlwaysStoppedAnimation(besitz.missing <= 0 ? kChartGut : kChartLinie),
            ),
          ),
          const SizedBox(height: 3),
          Text(text,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kDim, fontSize: 10.5)),
        ],
      );
}

/// Leader-Bild, oder ein leerer Rahmen, wenn der Katalog die Karte nicht kennt.
Widget leaderBild(OpCard? karte, double breite) => karte != null
    ? CardImage(card: karte, width: breite)
    : Container(
        width: breite,
        height: breite * 88 / 63,
        decoration: BoxDecoration(color: kChip, borderRadius: BorderRadius.circular(7)),
        child: const Icon(Icons.person_outline, size: 18, color: kDim),
      );

/// Ein Turnierdeck als Zeile.
class DeckKachel extends StatelessWidget {
  final Deck deck;
  final DeckCoverage besitz;
  final DeckKontext kontext;

  const DeckKachel({super.key, required this.deck, required this.besitz, required this.kontext});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: kRow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => zeigeDeck(context, deck, kontext),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                leaderBild(deck.leaderId == null ? null : kontext.karteVon(deck.leaderId!), 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(deck.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
                          ),
                          const SizedBox(width: 6),
                          Chip2('${deck.set} · ${deck.formatLabel}', fontSize: 9.5),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [deck.placement, deck.tournament, deck.host, deck.region]
                            .where((x) => x != null && x.isNotEmpty)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kDim, fontSize: 11.5),
                      ),
                      const SizedBox(height: 6),
                      BesitzBalken(besitz: besitz, text: '${besitz.owned} von ${besitz.needed} Karten in deiner Sammlung'),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: kDim, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Griff oben an einem ziehbaren Blatt.
class BlattGriff extends StatelessWidget {
  const BlattGriff({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 42,
          height: 5,
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(color: const Color(0xFF3A3F47), borderRadius: BorderRadius.circular(3)),
        ),
      );
}

/// Ziehbares Blatt mit einer Liste - fuer Deck, Leader und Turnier gleich.
Future<void> zeigeListenBlatt(BuildContext context, List<Widget> Function(BuildContext ctx) inhalt) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [const BlattGriff(), ...inhalt(ctx)],
        ),
      ),
    );

/// Decklist mit Abgleich gegen die Sammlung.
Future<void> zeigeDeck(BuildContext context, Deck deck, DeckKontext kontext) {
  final besitz = DeckCoverage.von(deck, kontext.besitz);
  return zeigeListenBlatt(
    context,
    (ctx) => [
      Text(deck.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19)),
      const SizedBox(height: 4),
      Text(
        [deck.player, deck.placement, deck.tournament, deck.host, deck.date]
            .where((x) => x != null && x.isNotEmpty)
            .join(' · '),
        style: const TextStyle(color: kDim, fontSize: 12),
      ),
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
                  Text('${besitz.owned} von ${besitz.needed} Karten',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  Text(besitz.missing == 0 ? 'Du hast alles!' : esFehlen(besitz.missing),
                      style: TextStyle(color: besitz.missing == 0 ? kOk : kDim, fontSize: 12)),
                ],
              ),
            ),
            Text('${(besitz.ratio * 100).round()} %',
                style: TextStyle(
                    color: besitz.missing == 0 ? kOk : kGold, fontWeight: FontWeight.bold, fontSize: 20)),
          ],
        ),
      ),
      if (kontext.alsEigenesDeck != null) ...[
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            onPressed: () => kontext.alsEigenesDeck!(deck),
            icon: const Icon(Icons.copy_all_outlined, size: 18),
            label: const Text('Als eigenes Deck übernehmen'),
          ),
        ),
      ],
      if (besitz.missing > 0 && kontext.aufWunschliste != null) ...[
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => kontext.aufWunschliste!(kontext.fehlende(deck)),
            icon: const Icon(Icons.star_border, size: 18),
            label: Text('${besitz.missing} fehlende Karten auf die Wunschliste'),
          ),
        ),
      ],
      const SizedBox(height: 16),
      const Text('Decklist', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
      const SizedBox(height: 8),
      for (final eintrag in deck.cards) _kartenZeile(ctx, eintrag, kontext),
    ],
  );
}

Widget _kartenZeile(BuildContext context, DeckCard eintrag, DeckKontext kontext) {
  final karte = kontext.karteVon(eintrag.id);
  final hat = kontext.besitz(eintrag.id);
  final genug = hat >= eintrag.qty;
  return Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        if (karte != null)
          GestureDetector(
            onTap: () => FullScreenCard.show(context, karte),
            child: CardImage(card: karte, width: 34),
          )
        else
          Container(
            width: 34,
            height: 47,
            decoration: BoxDecoration(color: kChip, borderRadius: BorderRadius.circular(5)),
          ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(karte?.name ?? eintrag.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              Text(eintrag.id, style: const TextStyle(fontSize: 10.5, color: kDim)),
            ],
          ),
        ),
        Text('$hat/${eintrag.qty}',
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
