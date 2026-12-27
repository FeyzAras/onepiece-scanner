import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'angaben.dart';
import 'anzahl_regler.dart';
import 'card_model.dart';
import 'collection_view.dart' show CollectionEntry;
import 'spiel.dart';
import 'tauschliste.dart';
import 'widgets.dart';

/// Die Tauschliste: zeigen, verschicken und Getauschtes aus der Sammlung nehmen.
class TauschlisteSeite extends StatefulWidget {
  final Spiel spiel;

  /// Die aktuelle Sammlung. Als Funktion, weil sie sich aendert, waehrend die Seite offen ist -
  /// [stand] meldet, wann.
  final List<CollectionEntry> Function() sammlung;
  final Listenable stand;
  final double Function(OpCard karte) preisVon;

  /// Name der selbst gewaehlten Cardmarket-Ausgabe, oder null.
  final String? Function(OpCard karte)? ausgabeVon;
  final String Function() preisStand;

  /// Nimmt die Exemplare aus der Sammlung. Sie stehen danach unter "Gelöschte Karten".
  final void Function(List<CollectionEntry> exemplare) onGetauscht;

  /// Nimmt nur den Tausch-Merker weg.
  final void Function(List<CollectionEntry> exemplare) onNichtMehr;

  const TauschlisteSeite({
    super.key,
    required this.spiel,
    required this.sammlung,
    required this.stand,
    required this.preisVon,
    this.ausgabeVon,
    required this.preisStand,
    required this.onGetauscht,
    required this.onNichtMehr,
  });

  static Future<void> oeffnen(BuildContext context, TauschlisteSeite seite) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => seite));

  @override
  State<TauschlisteSeite> createState() => _TauschlisteSeiteState();
}

class _TauschlisteSeiteState extends State<TauschlisteSeite> {
  /// Angetippte Posten und wie viele Exemplare davon.
  final Map<(String, Angaben), int> _gewaehlt = {};

  int _von(TauschPosten p) {
    final n = _gewaehlt[p.schluessel] ?? 0;
    return n > p.anzahl ? p.anzahl : n;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.stand,
        builder: (context, _) {
          final posten = Tauschliste.posten(widget.sammlung(), widget.preisVon, ausgabeVon: widget.ausgabeVon);
          final auswahl = [
            for (final p in posten)
              if (_von(p) > 0) p.nur(_von(p)),
          ];
          return Scaffold(
            backgroundColor: kBg,
            appBar: AppBar(
              backgroundColor: kSurface,
              title: const Text('Tauschliste', style: TextStyle(fontSize: 17)),
              actions: [
                if (posten.isNotEmpty)
                  IconButton(
                    tooltip: 'Liste kopieren',
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await Clipboard.setData(ClipboardData(text: _text(posten)));
                      messenger.showSnackBar(const SnackBar(content: Text('Liste kopiert.')));
                    },
                  ),
              ],
            ),
            body: posten.isEmpty ? _leer() : _liste(posten),
            // Hier statt am Ende der Seite: Ein Hinweis mit "Rückgängig" legt sich darueber und
            // nicht auf die Knoepfe
            bottomNavigationBar: posten.isEmpty ? null : _fuss(posten, auswahl),
          );
        },
      );

  String _text(List<TauschPosten> posten) =>
      Tauschliste.alsText(posten, spiel: widget.spiel, preisStand: widget.preisStand());

  Widget _leer() => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Noch keine Karten zum Tauschen.\n\n'
            'So kommen Karten auf die Liste:\n'
            'eine Karte in der Sammlung öffnen und ⇄ antippen,\n'
            'oder mehrere auswählen und „Zum Tauschen" antippen.',
            textAlign: TextAlign.center,
            style: TextStyle(color: kDim, height: 1.6, fontSize: 13),
          ),
        ),
      );

  Widget _liste(List<TauschPosten> posten) {
    final karten = Tauschliste.anzahl(posten);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      itemCount: posten.length + 1,
      itemBuilder: (context, i) => i > 0
          ? _zeile(posten[i - 1])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(karten == 1 ? '1 Karte' : '$karten Karten',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                    Text(formatEuro(Tauschliste.wert(posten)),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kGold)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  posten.any((p) => p.preis <= 0)
                      ? 'Zum Cardmarket-Trendpreis. Karten ohne Preis fehlen in der Summe.'
                      : 'Zum Cardmarket-Trendpreis.',
                  style: const TextStyle(fontSize: 11, color: kDim),
                ),
                const SizedBox(height: 4),
                const Text('Tippe an, was du getauscht hast – unten siehst du den Wert zusammen.',
                    style: TextStyle(fontSize: 11, color: kDim)),
                const SizedBox(height: 10),
              ],
            ),
    );
  }

  Widget _zeile(TauschPosten p) {
    final n = _von(p), an = n > 0;
    return InkWell(
      onTap: () => setState(() => an ? _gewaehlt.remove(p.schluessel) : _gewaehlt[p.schluessel] = p.anzahl),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(an ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 22, color: an ? kGold : kDim, semanticLabel: an ? 'ausgewählt' : 'nicht ausgewählt'),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: () => FullScreenCard.show(context, p.karte),
              child: CardImage(card: p.karte, width: 40, radius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${p.anzahl > 1 ? '${p.anzahl}× ' : ''}${p.karte.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  Text(p.druck,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kDim)),
                  Text(
                    [
                      if (p.angaben.kurz.isNotEmpty) p.angaben.kurz,
                      p.preis > 0 ? '${p.anzahl > 1 ? 'je ' : ''}${formatEuro(p.preis)}' : 'kein Preis',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: kGold),
                  ),
                ],
              ),
            ),
            if (an && p.anzahl > 1)
              AnzahlRegler(
                anzahl: n,
                onMinus: () => setState(() => n == 1 ? _gewaehlt.remove(p.schluessel) : _gewaehlt[p.schluessel] = n - 1),
                onPlus: n == p.anzahl ? null : () => setState(() => _gewaehlt[p.schluessel] = n + 1),
              ),
          ],
        ),
      ),
    );
  }

  Widget _fuss(List<TauschPosten> posten, List<TauschPosten> auswahl) {
    final karten = Tauschliste.anzahl(auswahl);
    void fertig(void Function(List<CollectionEntry>) tun) {
      _gewaehlt.clear();
      tun([for (final p in auswahl) ...p.exemplare]);
    }

    return Material(
      color: kSurface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (karten == 0)
                FilledButton.icon(
                  onPressed: () => SharePlus.instance
                      .share(ShareParams(text: _text(posten), subject: '${widget.spiel.kurz} Tauschliste')),
                  icon: const Icon(Icons.share, size: 18),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  label: const Text('Liste verschicken'),
                )
              else ...[
                Text('${karten == 1 ? '1 Karte' : '$karten Karten'} · ${formatEuro(Tauschliste.wert(auswahl))}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => fertig(widget.onNichtMehr),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: kChip),
                          minimumSize: const Size.fromHeight(46),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: const Text('Von der Liste'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => fertig(widget.onGetauscht),
                        icon: const Icon(Icons.swap_horiz, size: 20),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        label: const Text('Getauscht'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text('„Getauscht" nimmt die Karten aus deiner Sammlung.',
                    style: TextStyle(fontSize: 11, color: kDim)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
