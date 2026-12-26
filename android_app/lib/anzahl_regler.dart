import 'package:flutter/material.dart';

import 'card_model.dart';
import 'widgets.dart';

/// Minus, Anzahl, Plus. Null fuer eine Richtung graut deren Knopf aus.
class AnzahlRegler extends StatelessWidget {
  final int anzahl;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  /// Beim letzten Exemplar zeigt das Minus einen Papierkorb - dann verschwindet die Karte.
  final bool letztesLoescht;
  final String minusHinweis;
  final String plusHinweis;

  const AnzahlRegler({
    super.key,
    required this.anzahl,
    required this.onMinus,
    required this.onPlus,
    this.letztesLoescht = false,
    this.minusHinweis = 'Eine weniger',
    this.plusHinweis = 'Eine mehr',
  });

  @override
  Widget build(BuildContext context) {
    Widget knopf(IconData icon, String hinweis, VoidCallback? onTap) => IconButton.filledTonal(
          onPressed: onTap,
          tooltip: hinweis,
          icon: Icon(icon, size: 20),
          constraints: const BoxConstraints.tightFor(width: 42, height: 42),
          padding: EdgeInsets.zero,
          style: IconButton.styleFrom(
            backgroundColor: kChip,
            foregroundColor: Colors.white,
            disabledBackgroundColor: kChip.withValues(alpha: 0.4),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        knopf(letztesLoescht && anzahl == 1 ? Icons.delete_outline : Icons.remove, minusHinweis, onMinus),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44),
          child: Text('×$anzahl',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: kGold)),
        ),
        knopf(Icons.add, plusHinweis, onPlus),
      ],
    );
  }
}

/// Leiste im Scanner: die zuletzt gescannte Karte, mit Plus fuer weitere gleiche.
///
/// Der Scanner nimmt dieselbe Karte erst nach einigen Sekunden erneut auf, damit sie nicht
/// aus Versehen doppelt landet. Wer vier gleiche hat, tippt hier dreimal auf Plus.
class ZuletztGescannt extends StatelessWidget {
  final OpCard karte;

  /// Exemplare dieser Karte im Zielordner.
  final int anzahl;
  final VoidCallback onPlus;
  final VoidCallback onMinus;
  final VoidCallback onSchliessen;

  /// Andere Ausgabe derselben Karte waehlen - fuer Spiele, in denen sich die Ausgabe nicht
  /// immer von der Karte ablesen laesst. Null = kein Knopf.
  final VoidCallback? onAusgabe;

  const ZuletztGescannt({
    super.key,
    required this.karte,
    required this.anzahl,
    required this.onPlus,
    required this.onMinus,
    required this.onSchliessen,
    this.onAusgabe,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
      decoration: BoxDecoration(
        color: kSurface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kChip),
      ),
      child: Row(
        children: [
          CardImage(card: karte, width: 32, radius: BorderRadius.circular(4)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(karte.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                if (onAusgabe == null)
                  Text('${karte.baseId} · ${karte.motivName}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: kDim))
                else
                  Tooltip(
                    message: 'Andere Ausgabe wählen',
                    child: InkWell(
                      onTap: onAusgabe,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                [karte.baseId, if (karte.foil) karte.motivName, karte.produkt ?? ''].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: kGold),
                              ),
                            ),
                            const Icon(Icons.arrow_drop_down, size: 18, color: kGold),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          AnzahlRegler(
            anzahl: anzahl,
            onMinus: onMinus,
            onPlus: onPlus,
            letztesLoescht: true,
            minusHinweis: 'Eine wieder entfernen',
            plusHinweis: 'Noch eine gleiche Karte',
          ),
          IconButton(
            onPressed: onSchliessen,
            tooltip: 'Ausblenden',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 17, color: kDim),
          ),
        ],
      ),
    );
  }
}
