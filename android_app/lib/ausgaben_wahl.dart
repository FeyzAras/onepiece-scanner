import 'package:flutter/material.dart';

import 'card_model.dart';
import 'druck_karte.dart';
import 'widgets.dart';

/// Blatt "Welche Ausgabe hast du?" fuer Spiele, in denen dieselbe Karte immer wieder neu
/// gedruckt wird: alle Drucke, neueste zuerst, umschaltbar zwischen normal und Foil.
///
/// Gibt die gewaehlte Karte zurueck, oder null. Ein Sumpf hat ueber 900 Ausgaben - deshalb
/// die Suche und eine Liste, die nur Sichtbares aufbaut.
class AusgabenWahl extends StatefulWidget {
  final DruckKarte karte;
  final double Function(OpCard karte) preisVon;
  final int Function(OpCard karte) besitzVon;
  final String titel;

  /// Fuer die Foil-Fassung eines Drucks. Null = nur normale Fassungen zeigen.
  final OpCard? Function(DruckKarte druck)? foilVon;

  const AusgabenWahl({
    super.key,
    required this.karte,
    required this.preisVon,
    required this.besitzVon,
    required this.titel,
    this.foilVon,
  });

  static Future<OpCard?> zeigen(
    BuildContext context, {
    required DruckKarte karte,
    required double Function(OpCard karte) preisVon,
    required int Function(OpCard karte) besitzVon,
    OpCard? Function(DruckKarte druck)? foilVon,
    String titel = 'Welche Ausgabe hast du?',
  }) =>
      showModalBottomSheet<OpCard>(
        context: context,
        backgroundColor: kSurface,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (_) => AusgabenWahl(
          karte: karte,
          preisVon: preisVon,
          besitzVon: besitzVon,
          foilVon: foilVon,
          titel: titel,
        ),
      );

  @override
  State<AusgabenWahl> createState() => _AusgabenWahlState();
}

class _AusgabenWahlState extends State<AusgabenWahl> {
  static const _hoehe = 72.0;

  late bool _foil = widget.karte.foil;
  String _suche = '';
  ScrollController? _scroll;

  DruckKarte get karte => widget.karte;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  bool get _hatFoil => widget.foilVon != null && karte.karte.drucke.any((d) => d.fassungen == 3);

  /// Was die Liste gerade zeigt. Drucke, die es nur als Foil gibt, stehen in beiden Ansichten.
  List<OpCard> get _liste {
    final w = falte(_suche);
    return [
      for (final d in karte.karte.drucke)
        if (w.isEmpty || d.set.suchName.contains(w) || falte(d.id).contains(w) || d.set.datum.startsWith(w))
          if (!_foil || d.fassungen == 2)
            d
          else if (d.fassungen == 3)
            ?widget.foilVon?.call(d),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final liste = _liste;
    // Beim Oeffnen zur aktuellen Ausgabe springen
    final platz = liste.indexWhere((k) => k.id == karte.id);
    _scroll ??= ScrollController(initialScrollOffset: platz > 3 ? (platz - 1) * _hoehe : 0);
    final foilName = karte.spiel.foilName;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 2),
                child: Text(widget.titel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  '${karte.name} · ${karte.karte.drucke.length} Ausgaben, neueste zuerst',
                  style: const TextStyle(fontSize: 12, color: kDim),
                ),
              ),
              if (_hatFoil)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final foil in [false, true])
                        ChoiceChip(
                          label: Text(foil ? foilName ?? 'Foil' : 'Normal', style: const TextStyle(fontSize: 12.5)),
                          selected: _foil == foil,
                          showCheckmark: false,
                          selectedColor: kGold,
                          backgroundColor: kRow,
                          side: BorderSide.none,
                          labelStyle: TextStyle(color: _foil == foil ? const Color(0xFF241A00) : kDim),
                          onSelected: (_) => setState(() => _foil = foil),
                        ),
                    ],
                  ),
                ),
              if (karte.karte.drucke.length > 12)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: TextField(
                    onChanged: (v) => setState(() => _suche = v),
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Set, Kürzel, Nummer oder Jahr …',
                      prefixIcon: const Icon(Icons.search, size: 18, color: kDim),
                      filled: true,
                      fillColor: kRow,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              if (liste.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Text('Keine Ausgabe passt.', style: TextStyle(color: kDim)),
                )
              else
                Flexible(
                  child: ListView.builder(
                    controller: _scroll,
                    shrinkWrap: liste.length < 12,
                    itemExtent: _hoehe,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: liste.length,
                    itemBuilder: (context, i) => _zeile(liste[i] as DruckKarte),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _zeile(DruckKarte k) {
    final aktuell = k.id == karte.id;
    final preis = widget.preisVon(k), besitz = widget.besitzVon(k);
    final spiel = k.spiel;
    return InkWell(
      onTap: () => Navigator.pop(context, k),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: aktuell
            ? BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: kGold))
            : null,
        child: Row(
          children: [
            GestureDetector(
              onTap: () => FullScreenCard.show(context, k),
              child: CardImage(card: k, width: 42, radius: BorderRadius.circular(4)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(k.set.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  Text(
                    [
                      k.baseId,
                      if (k.motivName != 'Normal') k.motivName,
                      spiel.seltenheitKurz(k.rarity),
                      if (k.set.jahr > 0) '${k.set.jahr}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: kDim),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(preis > 0 ? formatEuro(preis) : '–',
                    style: const TextStyle(fontSize: 13, color: kGold, fontWeight: FontWeight.w700)),
                if (besitz > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Chip2('×$besitz', background: kAccent, foreground: Colors.white, fontSize: 10),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
