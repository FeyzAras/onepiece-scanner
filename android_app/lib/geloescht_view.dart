import 'package:flutter/material.dart';

import 'angaben.dart';
import 'card_model.dart';
import 'collection_store.dart';
import 'geloescht.dart';
import 'widgets.dart';

/// "26.12.2026, 15:04"
String datumUhrzeit(DateTime t) {
  String z(int n) => n.toString().padLeft(2, '0');
  return '${z(t.day)}.${z(t.month)}.${t.year}, ${z(t.hour)}:${z(t.minute)}';
}

/// Verlauf der geloeschten Karten: ansehen, einzeln oder als Gruppe zurueckholen, leeren.
class GeloeschtSeite extends StatelessWidget {
  final GeloeschteKarten geloescht;
  final OpCard? Function(String id) karteVon;
  final void Function(List<GeloeschteKarte> karten) onWiederherstellen;
  final VoidCallback onLeeren;

  const GeloeschtSeite({
    super.key,
    required this.geloescht,
    required this.karteVon,
    required this.onWiederherstellen,
    required this.onLeeren,
  });

  static Future<void> oeffnen(BuildContext context, GeloeschtSeite seite) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => seite));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: geloescht,
      builder: (context, _) {
        final zeilen = <Widget Function()>[];
        for (final gruppe in geloescht.gruppen) {
          zeilen.add(() => _gruppenKopf(gruppe));
          for (final stapel in _stapel(gruppe)) {
            zeilen.add(() => _zeile(context, stapel));
          }
        }
        return Scaffold(
          backgroundColor: kBg,
          appBar: AppBar(
            backgroundColor: kSurface,
            title: const Text('Gelöschte Karten', style: TextStyle(fontSize: 17)),
            actions: [
              if (!geloescht.leer)
                IconButton(
                  tooltip: 'Verlauf leeren',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: () => _leeren(context),
                ),
            ],
          ),
          body: geloescht.leer
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Noch nichts gelöscht.\n\n'
                      'Karten, die du aus der Sammlung entfernst, stehen danach hier '
                      'und lassen sich zurückholen.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: kDim, height: 1.5, fontSize: 13),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                  itemCount: zeilen.length + 1,
                  itemBuilder: (_, i) => i == 0
                      ? Text(
                          '${kartenZahl(geloescht.anzahl)} · die letzten ${GeloeschteKarten.hoechstens} bleiben erhalten',
                          style: const TextStyle(fontSize: 11.5, color: kDim),
                        )
                      : zeilen[i - 1](),
                ),
        );
      },
    );
  }

  /// Gleiche Karten einer Gruppe aus demselben Ordner als eine Zeile mit Anzahl. Verschiedene
  /// Sprachen oder Zustaende bleiben getrennt - man will ja die richtige zurueck.
  static List<List<GeloeschteKarte>> _stapel(List<GeloeschteKarte> gruppe) {
    final je = <(String, String, Angaben), List<GeloeschteKarte>>{};
    for (final g in gruppe) {
      je.putIfAbsent((g.scan.cardId, g.scan.folderId, g.scan.angaben), () => []).add(g);
    }
    return je.values.toList();
  }

  Widget _gruppenKopf(List<GeloeschteKarte> gruppe) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${datumUhrzeit(gruppe.first.geloeschtAm)} · ${gruppe.length == 1 ? '1 Karte' : '${gruppe.length} Karten'}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFFD7DBE0)),
              ),
            ),
            if (gruppe.length > 1)
              TextButton(
                onPressed: () => onWiederherstellen(gruppe),
                child: const Text('Alle zurückholen', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
      );

  Widget _zeile(BuildContext context, List<GeloeschteKarte> stapel) {
    final g = stapel.first;
    final karte = karteVon(g.scan.cardId);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          if (karte != null)
            GestureDetector(
              onTap: () => FullScreenCard.show(context, karte),
              child: CardImage(card: karte, width: 40, radius: BorderRadius.circular(4)),
            )
          else
            Container(
              width: 40,
              height: 56,
              decoration: BoxDecoration(color: kChip, borderRadius: BorderRadius.circular(4)),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${stapel.length > 1 ? '${stapel.length}× ' : ''}${karte?.name ?? g.scan.cardId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                Text(
                  [
                    if (karte != null) '${karte.baseId} · ${karte.motivName}',
                    if (g.scan.angaben.kurz.isNotEmpty) g.scan.angaben.kurz,
                    if (g.ordnerName.isNotEmpty) 'aus „${g.ordnerName}"',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: kDim),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: stapel.length > 1 ? 'Alle ${stapel.length} zurückholen' : 'In die Sammlung zurückholen',
            onPressed: () => onWiederherstellen(stapel),
            icon: const Icon(Icons.restore, color: kGold),
          ),
        ],
      ),
    );
  }

  Future<void> _leeren(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurface,
        title: const Text('Verlauf leeren?'),
        content: Text('${geloescht.anzahl} gelöschte Karten lassen sich danach nicht mehr zurückholen. '
            'Deine Sammlung bleibt, wie sie ist.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leeren')),
        ],
      ),
    );
    if (ok == true) onLeeren();
  }
}
