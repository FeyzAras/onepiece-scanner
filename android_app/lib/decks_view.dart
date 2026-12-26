import 'package:flutter/material.dart';

import 'card_model.dart';
import 'deck_details.dart';
import 'deck_model.dart';
import 'meta_model.dart';
import 'meta_view.dart';
import 'my_decks.dart';
import 'my_decks_view.dart';
import 'widgets.dart';

/// Reiter "Decks": die Meta (Tierlist, Turnierdecks, Turniere) und die eigenen Decks.
class DecksView extends StatefulWidget {
  /// Decklisten und Ranglisten von OnePieceTopDecks.
  final DeckData? data;

  /// Ranglisten nach Siegquote von Limitless.
  final MetaDaten? meta;
  final bool loading;

  /// Wie oft die Karte mit dieser Nummer in der Sammlung liegt (Artwork egal).
  final int Function(String baseId) ownedCount;
  final OpCard? Function(String baseId) cardOf;
  final VoidCallback onRefresh;

  /// Fehlende Deck-Karten vormerken (liegt in main.dart). Null = ohne Wunschliste.
  final void Function(Map<String, int> karten)? aufWunschliste;

  /// Eigene Decks. Null = nur die Meta.
  final DeckUmgebung? umgebung;

  const DecksView({
    super.key,
    required this.data,
    this.meta,
    required this.loading,
    required this.ownedCount,
    required this.cardOf,
    required this.onRefresh,
    this.aufWunschliste,
    this.umgebung,
  });

  @override
  State<DecksView> createState() => _DecksViewState();
}

class _DecksViewState extends State<DecksView> {
  /// false = Meta, true = eigene Decks
  bool _meine = false;

  @override
  Widget build(BuildContext context) {
    final umgebung = widget.umgebung;
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: kSurface,
          padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8, left: 14, right: 14, bottom: 4),
          child: umgebung == null ? null : _umschalter(umgebung),
        ),
        Expanded(
          // Beide bleiben aufgebaut: Wer kurz in ein eigenes Deck schaut, findet Filter und
          // Stelle in der Tierlist danach unveraendert vor.
          child: IndexedStack(
            index: _meine && umgebung != null ? 1 : 0,
            sizing: StackFit.expand,
            children: [
              MetaView(
                decks: widget.data,
                meta: widget.meta,
                laedt: widget.loading,
                onAktualisieren: widget.onRefresh,
                kontext: DeckKontext(
                  besitz: widget.ownedCount,
                  karteVon: widget.cardOf,
                  aufWunschliste: widget.aufWunschliste,
                  alsEigenesDeck: umgebung == null ? null : (deck) => _alsEigenesDeck(umgebung, deck),
                ),
              ),
              if (umgebung != null) MeineDeckListe(umgebung: umgebung),
            ],
          ),
        ),
      ],
    );
  }

  Widget _umschalter(DeckUmgebung umgebung) => ListenableBuilder(
        listenable: umgebung.decks,
        builder: (context, _) => SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: false, label: Text('Meta'), icon: Icon(Icons.emoji_events_outlined, size: 18)),
            ButtonSegment(
              value: true,
              label: Text('Meine Decks${umgebung.decks.decks.isEmpty ? '' : ' (${umgebung.decks.decks.length})'}'),
              icon: const Icon(Icons.construction_outlined, size: 18),
            ),
          ],
          selected: {_meine},
          onSelectionChanged: (s) => setState(() => _meine = s.first),
        ),
      );

  /// Turnierdeck als Vorlage: Kopie unter "Meine Decks", dann direkt in den Editor.
  void _alsEigenesDeck(DeckUmgebung umgebung, Deck turnier) {
    final vorlage = DeckText.ausTurnierdeck(turnier, widget.cardOf);
    final id = umgebung.decks.anlegen(
      name: turnier.player != null && turnier.player!.isNotEmpty ? '${turnier.name} (${turnier.player})' : turnier.name,
      leaderId: vorlage.leaderId,
      karten: vorlage.karten,
    );
    // Unter dem Deck kann noch das Blatt seines Leaders oder Turniers offen sein
    Navigator.of(context).popUntil((r) => r is! PopupRoute);
    setState(() => _meine = true);
    DeckEditorSeite.oeffnen(context, umgebung, id);
  }
}
