import 'package:flutter/material.dart';

import 'spiel.dart';
import 'widgets.dart';

/// Was ein Spiel zeigt, solange seine Karten noch nicht da sind: beim ersten Oeffnen der
/// Download, danach kurz das Einlesen vom Geraet.
class SpielEinrichtung extends StatelessWidget {
  final Spiel spiel;

  /// Geladene und gesamte Bytes. Null, solange nichts heruntergeladen wird.
  final ({int geladen, int gesamt})? stand;

  /// Warum es nicht weitergeht, oder null.
  final String? fehler;
  final VoidCallback onErneut;

  const SpielEinrichtung({super.key, required this.spiel, this.stand, this.fehler, required this.onErneut});

  static String _mb(int bytes) => (bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final s = stand, laedt = s != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Icon(spiel.zeichen, size: 56, color: spiel.farbe),
            const SizedBox(height: 18),
            if (fehler != null) ...[
              const Text('Das hat nicht geklappt', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(fehler!, textAlign: TextAlign.center, style: const TextStyle(color: kDim, height: 1.4)),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onErneut,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Erneut versuchen'),
              ),
            ] else ...[
              Text(
                laedt ? 'Karten für ${spiel.kurz} werden geladen' : '${spiel.kurz} wird geöffnet',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 220,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: laedt && s.gesamt > 0 ? (s.geladen / s.gesamt).clamp(0, 1) : null,
                    minHeight: 6,
                    backgroundColor: kChip,
                    valueColor: const AlwaysStoppedAnimation(kChartLinie),
                  ),
                ),
              ),
              if (laedt) ...[
                const SizedBox(height: 10),
                Text('${_mb(s.geladen)} von ${_mb(s.gesamt)} MB', style: const TextStyle(fontSize: 13, color: kDim)),
                const SizedBox(height: 14),
                const Text(
                  'Nur beim ersten Mal. Danach liegt alles auf dem Handy, auch ohne Internet – '
                  'geladen werden nur noch neue Preise und Karten.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: kDim, height: 1.4),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
