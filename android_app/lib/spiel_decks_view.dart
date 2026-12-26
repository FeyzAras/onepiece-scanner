import 'package:flutter/material.dart';

import 'spiel_deck_editor.dart';
import 'spiel_deck_teile.dart';
import 'spiel_meta.dart';
import 'spiel_meta_ordnung.dart';
import 'spiel_meta_view.dart';
import 'spiel_precon_view.dart';
import 'widgets.dart';

enum _Teil { meta, precons, meine }

/// Reiter "Decks" fuer Magic, Pokémon, Lorcana und Fusion World: Ranglisten, bei Magic die
/// Precons, und die eigenen Decks.
class SpielDecksView extends StatefulWidget {
  final SpielDeckUmgebung umgebung;

  const SpielDecksView({super.key, required this.umgebung});

  @override
  State<SpielDecksView> createState() => _SpielDecksViewState();
}

class _SpielDecksViewState extends State<SpielDecksView> {
  _Teil _teil = _Teil.meta;
  PreconRegal? _regalJetzt;
  Object? _regalFuer;

  SpielDeckUmgebung get u => widget.umgebung;

  PreconRegal? get _regal {
    final precons = u.precons;
    if (precons == null) return null;
    final fuer = (identityHashCode(precons), identityHashCode(u.katalog), identityHashCode(u.meta));
    if (fuer != _regalFuer) {
      _regalFuer = fuer;
      _regalJetzt = PreconRegal(u.katalog, precons, kommandeurQuoten(u.meta, u.katalog));
    }
    return _regalJetzt;
  }

  @override
  Widget build(BuildContext context) {
    final magic = u.spiel.id == 'mtg';
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: kSurface,
          padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8, left: 14, right: 14, bottom: 4),
          child: ListenableBuilder(
            listenable: u.decks,
            builder: (context, _) {
              final n = u.decks.decks.length;
              final eigene = magic ? 'Meine' : 'Meine Decks';
              return SegmentedButton<_Teil>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment(value: _Teil.meta, label: Text('Meta')),
                  if (magic) const ButtonSegment(value: _Teil.precons, label: Text('Precons')),
                  ButtonSegment(value: _Teil.meine, label: Text(n == 0 ? eigene : '$eigene ($n)')),
                ],
                selected: {_teil},
                onSelectionChanged: (s) => setState(() => _teil = s.first),
              );
            },
          ),
        ),
        Expanded(
          // Alle bleiben aufgebaut: Filter und Stelle in der Liste ueberstehen das Umschalten
          child: IndexedStack(
            index: _teil.index,
            sizing: StackFit.expand,
            children: [
              SpielMetaView(
                umgebung: u,
                uebernehmen: _uebernehmen,
                preconsMit: (k) => _regal?.mit(k) ?? const [],
                preconZeigen: _preconZeigen,
              ),
              if (magic)
                SpielPreconView(umgebung: u, regal: _regal, zeigen: _preconZeigen)
              else
                const SizedBox.shrink(),
              SpielDeckListe(umgebung: u),
            ],
          ),
        ),
      ],
    );
  }

  void _preconZeigen(Precon p) {
    final regal = _regal;
    if (regal != null) zeigePrecon(context, u, regal, p, uebernehmen: _uebernehmen);
  }

  /// Fremdes Deck als Vorlage: Kopie unter "Meine Decks", dann direkt in den Editor.
  void _uebernehmen(
    String name,
    String? format,
    ({String? leaderId, String? partnerId, Map<String, int> karten}) vorlage,
  ) {
    final id = u.decks.anlegen(
      name: name,
      leaderId: vorlage.leaderId,
      partnerId: vorlage.partnerId,
      format: format,
      karten: vorlage.karten,
    );
    // Darunter koennen noch die Blaetter offen sein, die hierher fuehrten
    Navigator.of(context).popUntil((r) => r is! PopupRoute);
    setState(() => _teil = _Teil.meine);
    SpielDeckEditor.oeffnen(context, u, id);
  }
}
