import 'dart:async';

import 'package:flutter/material.dart';

import 'card_model.dart';
import 'karten_view.dart' show euroLesen;
import 'preis_alarm.dart';
import 'widgets.dart';
import 'zielpreis.dart';

/// Zeile "Zielpreis" im Kartenblatt: zeigt das Ziel und oeffnet das Blatt zum Setzen.
class ZielpreisZeile extends StatelessWidget {
  final Zielpreise zielpreise;
  final OpCard karte;
  final double preis;

  const ZielpreisZeile({super.key, required this.zielpreise, required this.karte, required this.preis});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: zielpreise,
        builder: (context, _) {
          final ziel = zielpreise.von(karte.id);
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Material(
              color: kRow,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => ZielpreisBlatt.zeigen(context, zielpreise: zielpreise, karte: karte, preis: preis),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
                  child: Row(
                    children: [
                      Icon(ziel == null ? Icons.notification_add_outlined : Icons.notifications_active,
                          size: 20, color: ziel == null ? kDim : kGold),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(ziel == null ? 'Zielpreis setzen' : 'Zielpreis: ${ziel.text}',
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                            Text(
                              ziel == null
                                  ? 'Mitteilung, wenn diese Karte deinen Preis erreicht.'
                                  : ziel.erreicht(preis)
                                      ? 'Heute erreicht.'
                                      : 'Du bekommst eine Mitteilung, sobald er erreicht ist.',
                              style: TextStyle(
                                  fontSize: 11, color: ziel != null && ziel.erreicht(preis) ? kOk : kDim, height: 1.3),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, color: kDim),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// Blatt zum Setzen, Aendern und Entfernen eines Zielpreises.
class ZielpreisBlatt extends StatefulWidget {
  final Zielpreise zielpreise;
  final OpCard karte;

  /// Heutiger Preis, 0 = keiner.
  final double preis;

  const ZielpreisBlatt({super.key, required this.zielpreise, required this.karte, required this.preis});

  static Future<void> zeigen(
    BuildContext context, {
    required Zielpreise zielpreise,
    required OpCard karte,
    required double preis,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final erlaubt = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => ZielpreisBlatt(zielpreise: zielpreise, karte: karte, preis: preis),
    );
    if (erlaubt != false) return;
    messenger?.showSnackBar(const SnackBar(
      content: Text('Gespeichert, aber Mitteilungen sind für die App blockiert. '
          'Erreichte Zielpreise stehen unter „Preisänderungen".'),
      duration: Duration(seconds: 8),
      persist: false,
      action: SnackBarAction(label: 'Erlauben', onPressed: PreisAlarmKanal.einstellungenOeffnen),
    ));
  }

  @override
  State<ZielpreisBlatt> createState() => _ZielpreisBlattState();
}

class _ZielpreisBlattState extends State<ZielpreisBlatt> {
  late final Zielpreis? _bisher = widget.zielpreise.von(widget.karte.id);
  late final _unter = TextEditingController(text: _zahl(_bisher?.unter));
  late final _ueber = TextEditingController(text: _zahl(_bisher?.ueber));
  bool _speichert = false;

  static String _zahl(double? v) => v == null ? '' : v.toStringAsFixed(2).replaceAll('.', ',');

  @override
  void dispose() {
    _unter.dispose();
    _ueber.dispose();
    super.dispose();
  }

  /// Was in den Feldern steht, und warum es so nicht geht.
  ({Zielpreis? ziel, String? fehler}) get _eingabe {
    int? cent(TextEditingController c) {
      final v = euroLesen(c.text);
      return v == null ? null : (v * 100).round();
    }

    final u = cent(_unter), o = cent(_ueber);
    for (final (feld, wert) in [(_unter, u), (_ueber, o)]) {
      if (feld.text.trim().isNotEmpty && (wert == null || wert < 1)) {
        return (ziel: null, fehler: 'Bitte einen Betrag wie 4,50 eintragen.');
      }
    }
    if (u == null && o == null) return (ziel: null, fehler: null);
    if (u != null && o != null && u >= o) {
      return (ziel: null, fehler: 'Der untere Betrag muss kleiner sein als der obere.');
    }
    return (ziel: Zielpreis(unterCent: u, ueberCent: o).mitBezug(widget.preis), fehler: null);
  }

  Future<void> _speichern(Zielpreis ziel) async {
    setState(() => _speichert = true);
    // Erst speichern: Wer bei der Frage nach den Mitteilungen die App schliesst, behaelt sein Ziel
    widget.zielpreise.setzen(widget.karte.id, ziel);
    final erlaubt = await PreisAlarmKanal.erlaubt() || await PreisAlarmKanal.erlaubnisAnfragen();
    if (mounted) Navigator.pop(context, erlaubt);
  }

  @override
  Widget build(BuildContext context) {
    final (:ziel, :fehler) = _eingabe;
    final preis = widget.preis, k = widget.karte;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Zielpreis', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Row(
                children: [
                  CardImage(card: k, width: 38, radius: BorderRadius.circular(4)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(k.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        Text(k.spiel.istOnePiece ? '${k.id} · ${k.motivName}' : k.kurzzeile,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: kDim)),
                        Text(preis > 0 ? 'heute ${formatEuro(preis)}' : 'heute kein Preis',
                            style: const TextStyle(fontSize: 12.5, color: kGold, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Mitteilung, sobald die Karte …',
                  style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              _feld('höchstens so viel kostet', _unter, const [0.9, 0.75, 0.5]),
              const SizedBox(height: 12),
              _feld('mindestens so viel kostet', _ueber, const [1.25, 1.5, 2]),
              const SizedBox(height: 10),
              if (fehler != null)
                Text(fehler, style: const TextStyle(fontSize: 12, color: Color(0xFFFF8A8A)))
              else if (ziel != null && ziel.erreicht(preis))
                const Text(
                  'Das ist heute schon erreicht. Gemeldet wird, wenn der Preis erst wieder zurückgeht und '
                  'die Grenze danach noch einmal erreicht.',
                  style: TextStyle(fontSize: 12, color: kGold, height: 1.35),
                ),
              const SizedBox(height: 6),
              const Text(
                'Geprüft wird der Cardmarket-Trend, alle 6 Stunden im Hintergrund. Neue Preise gibt es einmal am '
                'Tag. Das geht auch für Karten, die du noch nicht hast, und bei ausgeschaltetem Preisalarm.',
                style: TextStyle(fontSize: 10.5, color: kDim, height: 1.35),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        if (_bisher != null) widget.zielpreise.setzen(k.id, null);
                        Navigator.pop(context);
                      },
                      child: Text(_bisher == null ? 'Abbrechen' : 'Entfernen'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: ziel == null || _speichert ? null : () => unawaited(_speichern(ziel)),
                      child: const Text('Speichern'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ein Betrag mit Vorschlaegen: [anteile] des heutigen Preises.
  Widget _feld(String text, TextEditingController c, List<double> anteile) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 118,
                child: TextField(
                  controller: c,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 15),
                  decoration: InputDecoration(
                    hintText: 'Betrag in €',
                    hintStyle: const TextStyle(fontSize: 13, color: kDim),
                    suffixText: '€',
                    filled: true,
                    fillColor: kRow,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: [
                    if (widget.preis >= 0.1)
                      for (final a in anteile)
                        ActionChip(
                          label: Text('${a < 1 ? '−' : '+'}${((a - 1).abs() * 100).round()} %',
                              style: const TextStyle(fontSize: 11)),
                          tooltip: formatEuro(widget.preis * a),
                          visualDensity: VisualDensity.compact,
                          labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                          backgroundColor: kRow,
                          side: BorderSide.none,
                          onPressed: () => setState(() => c.text = _zahl(widget.preis * a)),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
}
