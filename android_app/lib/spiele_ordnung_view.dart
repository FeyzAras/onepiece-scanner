import 'package:flutter/material.dart';

import 'spiel.dart';
import 'spiel_logo.dart';
import 'spiele_ordnung.dart';
import 'widgets.dart';

/// "Kartenspiele anpassen": am Griff ziehen zum Sortieren, Schalter zum Ein- und Ausblenden.
/// Jede Aenderung gilt sofort.
class SpieleOrdnungSeite extends StatefulWidget {
  final SpieleOrdnung ordnung;

  /// Zahl der Karten je Spiel - damit man sieht, was hinter einem ausgeblendeten Spiel liegt.
  final Map<String, int> karten;
  final void Function(SpieleOrdnung neu) onAendern;

  const SpieleOrdnungSeite({super.key, required this.ordnung, required this.karten, required this.onAendern});

  static Future<void> oeffnen(
    BuildContext context, {
    required SpieleOrdnung ordnung,
    required Map<String, int> karten,
    required void Function(SpieleOrdnung neu) onAendern,
  }) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => SpieleOrdnungSeite(ordnung: ordnung, karten: karten, onAendern: onAendern),
      ));

  @override
  State<SpieleOrdnungSeite> createState() => _SpieleOrdnungSeiteState();
}

class _SpieleOrdnungSeiteState extends State<SpieleOrdnungSeite> {
  late SpieleOrdnung _ordnung = widget.ordnung;

  void _aendern(SpieleOrdnung neu) {
    setState(() => _ordnung = neu);
    widget.onAendern(neu);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: kBg,
        appBar: AppBar(
          backgroundColor: kSurface,
          title: const Text('Kartenspiele anpassen', style: TextStyle(fontSize: 17)),
        ),
        body: ReorderableListView.builder(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 28),
          buildDefaultDragHandles: false,
          header: const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Text(
              'Zieh deine Spiele am Griff nach oben und blende aus, was du nicht spielst.',
              style: TextStyle(fontSize: 13.5, color: kDim, height: 1.4),
            ),
          ),
          footer: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              'Ausblenden löscht nichts: Sammlung, Sicherung und Preisalarm laufen weiter, und du kannst das Spiel '
              'hier jederzeit wieder einblenden.'
              '${_ordnung.einziges == null ? '\n\nBleibt nur ein Spiel übrig, öffnet die App es beim Start direkt.' : ''
                  '\n\n${_ordnung.einziges!.kurz} öffnet sich beim Start jetzt direkt. '
                  'Über „Spiel wechseln" kommst du auf die Startseite zurück.'}',
              style: const TextStyle(fontSize: 12, color: kDim, height: 1.45),
            ),
          ),
          itemCount: _ordnung.spiele.length,
          onReorderItem: (von, nach) => _aendern(_ordnung.verschoben(von, nach)),
          itemBuilder: (_, i) => _zeile(i, _ordnung.spiele[i]),
        ),
      );

  Widget _zeile(int platz, Spiel s) {
    final sichtbar = _ordnung.istSichtbar(s), letztes = _ordnung.einziges == s;
    final karten = widget.karten[s.id] ?? 0;
    final zusatz = [
      if (!sichtbar) 'ausgeblendet',
      if (karten > 0) kartenZahl(karten),
      if (letztes) 'ein Spiel bleibt immer sichtbar',
    ].join(' · ');
    return Padding(
      key: ValueKey('ordnung-${s.id}'),
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: kSurface,
        borderRadius: BorderRadius.circular(14),
        child: Row(
          children: [
            ReorderableDragStartListener(
              index: platz,
              child: Tooltip(
                message: '${s.kurz} verschieben',
                // Halten soll ziehen und keinen Hinweis zeigen
                triggerMode: TooltipTriggerMode.manual,
                child: const SizedBox(width: 46, height: 64, child: Icon(Icons.drag_handle, color: kDim)),
              ),
            ),
            Opacity(opacity: sichtbar ? 1 : 0.4, child: SpielLogo(s, breite: 74, hoehe: 42)),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.kurz,
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600, color: sichtbar ? Colors.white : kDim)),
                    if (zusatz.isNotEmpty) Text(zusatz, style: const TextStyle(fontSize: 11.5, color: kDim, height: 1.3)),
                  ],
                ),
              ),
            ),
            Semantics(
              label: '${s.kurz} anzeigen',
              child: Switch(
                key: ValueKey('zeigen-${s.id}'),
                value: sichtbar,
                onChanged: letztes ? null : (an) => _aendern(_ordnung.mitSichtbarkeit(s, an)),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}
