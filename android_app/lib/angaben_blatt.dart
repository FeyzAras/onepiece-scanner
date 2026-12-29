import 'package:flutter/material.dart';

import 'angaben.dart';
import 'anzahl_regler.dart';
import 'collection_view.dart' show CollectionEntry;
import 'spiel.dart';
import 'widgets.dart';

/// Was im [AngabenBlatt] gewaehlt wurde: die Aenderung, fuer wie viele Exemplare sie gilt, oder
/// dass diese Exemplare ganz weg sollen.
typedef AngabenErgebnis = ({AngabenAenderung aenderung, int anzahl, bool entfernen});

/// Blatt fuer Sprache und Zustand - als Vorgabe fuer neue Karten, fuer einzelne Exemplare und
/// fuer viele Karten auf einmal.
class AngabenBlatt extends StatefulWidget {
  final Spiel spiel;
  final String titel;
  final String? hinweis;

  /// Bisherige Angaben der betroffenen Exemplare. Sind sie verschieden, ist nichts vorgewaehlt,
  /// und was nicht angetippt wird, bleibt je Karte, wie es ist.
  final List<Angaben> bisher;

  /// Gehoeren die Exemplare zu einer Karte, kommen Tausch-Schalter, Entfernen und bei mehreren
  /// ein Regler dazu, fuer wie viele die Aenderung gilt.
  final bool exemplare;

  const AngabenBlatt({
    super.key,
    required this.spiel,
    required this.titel,
    this.hinweis,
    required this.bisher,
    this.exemplare = false,
  });

  static Future<AngabenErgebnis?> zeigen(
    BuildContext context, {
    required Spiel spiel,
    required String titel,
    String? hinweis,
    required List<Angaben> bisher,
    bool exemplare = false,
  }) =>
      showModalBottomSheet<AngabenErgebnis>(
        context: context,
        backgroundColor: kSurface,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (_) => AngabenBlatt(spiel: spiel, titel: titel, hinweis: hinweis, bisher: bisher, exemplare: exemplare),
      );

  @override
  State<AngabenBlatt> createState() => _AngabenBlattState();
}

class _AngabenBlattState extends State<AngabenBlatt> {
  /// Null, solange nichts angetippt ist.
  (Sprache?,)? _sprache;
  (Zustand?,)? _zustand;
  bool? _tausch;
  late int _anzahl = widget.bisher.length;

  /// Der gemeinsame Wert aller Exemplare, oder null, wenn sie sich unterscheiden.
  (T,)? _gemeinsam<T>(T Function(Angaben) von) {
    final werte = widget.bisher.map(von).toSet();
    return werte.length == 1 ? (werte.single,) : null;
  }

  @override
  Widget build(BuildContext context) {
    final sprache = _sprache ?? _gemeinsam((a) => a.sprache);
    final zustand = _zustand ?? _gemeinsam((a) => a.zustand);
    final z = zustand?.$1;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.titel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    if (widget.hinweis != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(widget.hinweis!, style: const TextStyle(fontSize: 12, color: kDim, height: 1.35)),
                      ),
                    _ueberschrift('Sprache', verschieden: sprache == null),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in [null, ...Sprache.fuer(widget.spiel)])
                          _chip(s?.label ?? 'Ohne Angabe', sprache != null && sprache.$1 == s, () => _sprache = (s,)),
                      ],
                    ),
                    _ueberschrift('Zustand', verschieden: zustand == null),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in [null, ...Zustand.values])
                          _chip(s?.code ?? 'Ohne Angabe', zustand != null && zustand.$1 == s, () => _zustand = (s,)),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(z == null ? 'Stufen wie bei Cardmarket, von Mint bis Poor.' : '${z.label}: ${z.text}',
                          style: const TextStyle(fontSize: 11.5, color: kDim)),
                    ),
                    if (widget.exemplare) ...[
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeThumbColor: kGold,
                        title: const Text('Zum Tauschen', style: TextStyle(fontSize: 14)),
                        subtitle:
                            const Text('Steht dann auf deiner Tauschliste.', style: TextStyle(fontSize: 11.5, color: kDim)),
                        value: _tausch ?? widget.bisher.every((a) => a.tausch),
                        onChanged: (an) => setState(() => _tausch = an),
                      ),
                      if (widget.bisher.length > 1)
                        Row(
                          children: [
                            Expanded(
                              child: Text('Für wie viele deiner ${widget.bisher.length}?', style: const TextStyle(fontSize: 14)),
                            ),
                            AnzahlRegler(
                              anzahl: _anzahl,
                              onMinus: _anzahl == 1 ? null : () => setState(() => _anzahl--),
                              onPlus: _anzahl == widget.bisher.length ? null : () => setState(() => _anzahl++),
                            ),
                          ],
                        ),
                    ],
                    const SizedBox(height: 12),
                    const Text(
                      'Der Preis in der App ist der Cardmarket-Trend. Er unterscheidet weder Sprache noch Zustand.',
                      style: TextStyle(fontSize: 11, color: kDim, height: 1.35),
                    ),
                  ],
                ),
              ),
            ),
            // Ausserhalb der Liste: Bei grosser Schrift muss man sonst erst nach unten blaettern
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Row(
                children: [
                  if (widget.exemplare) ...[
                    TextButton.icon(
                      onPressed: () => _fertig(entfernen: true),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFFF8A8A),
                        minimumSize: const Size(0, 46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      label: const Text('Entfernen'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _fertig,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                      child: const Text('Übernehmen'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _fertig({bool entfernen = false}) => Navigator.pop(context, (
        aenderung: AngabenAenderung(sprache: _sprache, zustand: _zustand, tausch: _tausch),
        anzahl: _anzahl,
        entfernen: entfernen,
      ));

  Widget _ueberschrift(String text, {required bool verschieden}) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(verschieden ? '$text · verschieden, bleibt so' : text,
            style: const TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
      );

  Widget _chip(String text, bool an, VoidCallback setzen) => ChoiceChip(
        label: Text(text, style: const TextStyle(fontSize: 12.5)),
        selected: an,
        showCheckmark: false,
        selectedColor: kGold,
        backgroundColor: kRow,
        side: BorderSide.none,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        labelStyle: TextStyle(color: an ? const Color(0xFF241A00) : Colors.white),
        onSelected: (_) => setState(setzen),
      );
}

/// Die Exemplare einer Karte, nach Sprache, Zustand und Tausch-Merker zusammengefasst. Antippen
/// aendert die Angaben, das Pfeil-Symbol setzt auf die Tauschliste.
class ExemplarZeilen extends StatelessWidget {
  final List<CollectionEntry> exemplare;
  final void Function(List<CollectionEntry> gruppe) onBearbeiten;
  final void Function(List<CollectionEntry> gruppe, bool an) onTausch;

  const ExemplarZeilen({super.key, required this.exemplare, required this.onBearbeiten, required this.onTausch});

  @override
  Widget build(BuildContext context) {
    final gruppen = <Angaben, List<CollectionEntry>>{};
    for (final e in exemplare) {
      gruppen.putIfAbsent(e.angaben, () => []).add(e);
    }
    return Column(children: [
      for (final g in gruppen.entries) _zeile(g.key, g.value, mitAnzahl: gruppen.length > 1),
    ]);
  }

  Widget _zeile(Angaben a, List<CollectionEntry> gruppe, {required bool mitAnzahl}) => Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => onBearbeiten(gruppe),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    if (mitAnzahl)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text('${gruppe.length}×',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: kGold)),
                      ),
                    Flexible(
                      child: Text(
                        a.kurz.isEmpty ? 'Sprache und Zustand angeben' : a.kurz,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: a.kurz.isEmpty ? kDim : Colors.white),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.edit_outlined, size: 15, color: kDim),
                  ],
                ),
              ),
            ),
          ),
          if (a.tausch) const Text('zum Tauschen', style: TextStyle(fontSize: 11.5, color: kGold)),
          IconButton(
            onPressed: () => onTausch(gruppe, !a.tausch),
            tooltip: a.tausch ? 'Von der Tauschliste nehmen' : 'Auf die Tauschliste',
            icon: Icon(Icons.swap_horiz, size: 22, color: a.tausch ? kGold : kDim),
          ),
        ],
      );
}
