import 'package:flutter/material.dart';

import 'anzahl_regler.dart';
import 'card_model.dart';
import 'widgets.dart';

/// Eine Karte im [AnzahlBlatt].
class AnzahlPosten {
  /// Null bei einer Karte, die der Katalog nicht kennt.
  final OpCard? karte;
  final String name;
  final String unten;

  /// Eigene Zeile unter der Karte, z.B. "Japanisch · NM". Leer = keine.
  final String zusatz;

  /// So viele Exemplare stehen zur Wahl. Vorgewaehlt sind alle.
  final int anzahl;

  /// Zeigt den Regler. Bei einer einzelnen Karte gibt es nichts einzustellen - es sei denn,
  /// dieselbe Karte steht in mehreren Zeilen.
  final bool waehlbar;

  const AnzahlPosten({
    required this.karte,
    required this.name,
    required this.unten,
    this.zusatz = '',
    required this.anzahl,
    required this.waehlbar,
  });
}

/// Eine Antwort im [AnzahlBlatt]. Sie schliesst das Blatt und gibt [wert] zurueck.
class AnzahlAntwort<T> {
  final T wert;

  /// Beschriftung zur gewaehlten Gesamtzahl, z.B. "3 Karten verschieben".
  final String Function(int gesamt) text;

  /// Was sie bedeutet. Gebraucht, wenn es mehrere Antworten gibt.
  final String Function(int gesamt)? erklaerung;
  final IconData? icon;
  final Color? farbe;

  const AnzahlAntwort({required this.wert, required this.text, this.erklaerung, this.icon, this.farbe});
}

/// Rueckfrage vor dem gemeinsamen Entfernen, Verschieben, Kopieren oder Anbieten: die Karten, bei
/// mehreren Exemplaren mit Regler. Gibt die Anzahl je Karte und die angetippte Antwort zurueck.
class AnzahlBlatt<T> extends StatefulWidget {
  final List<AnzahlPosten> posten;
  final String titel;
  final String hinweis;
  final List<AnzahlAntwort<T>> antworten;

  const AnzahlBlatt({
    super.key,
    required this.posten,
    required this.titel,
    required this.hinweis,
    required this.antworten,
  });

  static Future<({List<int> anzahl, T antwort})?> zeigen<T>(BuildContext context, AnzahlBlatt<T> blatt) =>
      showModalBottomSheet<({List<int> anzahl, T antwort})>(
        context: context,
        backgroundColor: kSurface,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (_) => blatt,
      );

  @override
  State<AnzahlBlatt<T>> createState() => _AnzahlBlattState<T>();
}

class _AnzahlBlattState<T> extends State<AnzahlBlatt<T>> {
  late final List<int> _anzahl = [for (final p in widget.posten) p.anzahl];

  int get _gesamt => _anzahl.fold<int>(0, (s, n) => s + n);

  void _fertig(AnzahlAntwort<T> a) => Navigator.pop(context, (anzahl: _anzahl, antwort: a.wert));

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(widget.titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(widget.hinweis, style: const TextStyle(fontSize: 12, color: kDim)),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: widget.posten.length,
                itemBuilder: (_, i) => _zeile(i),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: widget.antworten.length == 1 ? _eineAntwort(widget.antworten.single) : _mehrereAntworten(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _abbrechen() => TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen'));

  Widget _eineAntwort(AnzahlAntwort<T> a) => Row(
        children: [
          Expanded(child: _abbrechen()),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: _gesamt == 0 ? null : () => _fertig(a),
              style: FilledButton.styleFrom(
                backgroundColor: a.farbe,
                foregroundColor: a.farbe == null ? null : Colors.white,
                minimumSize: const Size.fromHeight(46),
              ),
              child: Text(a.text(_gesamt)),
            ),
          ),
        ],
      );

  /// Jede Antwort als eigene Flaeche mit Erklaerung. Antippen genuegt, vorgewaehlt ist keine.
  Widget _mehrereAntworten() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final a in widget.antworten)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: kChip,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _gesamt == 0 ? null : () => _fertig(a),
                  child: Opacity(
                    opacity: _gesamt == 0 ? 0.45 : 1,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Row(
                        children: [
                          if (a.icon != null) ...[Icon(a.icon, size: 22, color: kGold), const SizedBox(width: 12)],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(a.text(_gesamt), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                                if (a.erklaerung != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(a.erklaerung!(_gesamt),
                                        style: const TextStyle(fontSize: 11.5, color: Color(0xFFB7BEC7), height: 1.3)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          _abbrechen(),
        ],
      );

  Widget _zeile(int i) {
    final p = widget.posten[i];
    final karte = p.karte;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          if (karte != null)
            CardImage(card: karte, width: 36, radius: BorderRadius.circular(4))
          else
            Container(
                width: 36, height: 50, decoration: BoxDecoration(color: kChip, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                if (p.unten.isNotEmpty)
                  Text(p.unten,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kDim)),
                if (p.zusatz.isNotEmpty)
                  Text(p.zusatz,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kGold)),
              ],
            ),
          ),
          if (p.waehlbar)
            AnzahlRegler(
              anzahl: _anzahl[i],
              onMinus: _anzahl[i] == 0 ? null : () => setState(() => _anzahl[i]--),
              onPlus: _anzahl[i] == p.anzahl ? null : () => setState(() => _anzahl[i]++),
            ),
        ],
      ),
    );
  }
}
