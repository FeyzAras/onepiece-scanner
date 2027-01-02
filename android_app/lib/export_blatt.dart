import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_model.dart';
import 'card_versions.dart';
import 'collection_export.dart';
import 'collection_store.dart';
import 'collection_view.dart';
import 'datei_ablage.dart';
import 'ordner_logik.dart';
import 'spiel.dart';
import 'widgets.dart';

enum ExportAktion { speichern, teilen, kopieren }

/// Fertiger Export: Dateiname, Typ und Inhalt.
class ExportInhalt {
  final String name;
  final String mime;
  final Uint8List bytes;

  /// Der Inhalt als Text - zum Kopieren in die Zwischenablage.
  final String text;

  /// Wie viele Karten (Exemplare) darin stecken.
  final int karten;

  const ExportInhalt({required this.name, required this.mime, required this.bytes, required this.text, required this.karten});
}

/// Baut den Inhalt eines Exports. [eintraege] ist bereits auf den gewaehlten Ordner
/// eingegrenzt; [ordnerName] null heisst ganze Sammlung. Fuer die Sicherung muss
/// [sicherungRoh] den gespeicherten Zustand enthalten - sie umfasst immer alles.
ExportInhalt exportInhalt({
  required ExportFormat format,
  required List<CollectionEntry> eintraege,
  required double Function(OpCard card) preisVon,
  required int? Function(OpCard card) wahlVon,
  required KartenVersion? Function(OpCard card) versionVon,
  required String Function(String folderId) ordnerNameVon,
  String? ordnerName,
  String priceAsOf = '',
  String? sicherungRoh,
  DateTime? am,
  Spiel spiel = Spiel.onePiece,
  ExportOrdnung ordnung = ExportOrdnung.seltenheit,
}) {
  final name = CollectionExport.dateiname(
    format,
    ordnerName: format == ExportFormat.sicherung ? null : ordnerName,
    am: am,
    spiel: spiel,
  );
  switch (format) {
    case ExportFormat.cardmarket:
      final text = CollectionExport.buildCardmarketCsv(
          entries: eintraege, priceOf: preisVon, versionVon: versionVon, spiel: spiel, ordnung: ordnung);
      return ExportInhalt(name: name, mime: format.mime, bytes: DateiAblage.bytes(text), text: text, karten: eintraege.length);
    case ExportFormat.wunschliste:
      final text = CollectionExport.buildWunschliste(eintraege, spiel: spiel, ordnung: ordnung);
      return ExportInhalt(name: name, mime: format.mime, bytes: DateiAblage.bytes(text), text: text, karten: eintraege.length);
    case ExportFormat.tabelle:
      final text = CollectionExport.buildCsv(
        entries: eintraege,
        priceOf: preisVon,
        folderName: ordnerNameVon,
        choiceOf: wahlVon,
        priceAsOf: priceAsOf,
        spiel: spiel,
        ordnung: ordnung,
      );
      // Mit BOM, sonst zeigt Excel die Umlaute falsch an
      return ExportInhalt(
          name: name, mime: format.mime, bytes: DateiAblage.bytes(text, mitBom: true), text: text, karten: eintraege.length);
    case ExportFormat.sicherung:
      final text = CollectionExport.buildBackupJson(sicherungRoh ?? '{}', at: am);
      return ExportInhalt(name: name, mime: format.mime, bytes: DateiAblage.bytes(text), text: text, karten: eintraege.length);
  }
}

/// Blatt "Exportieren": welcher Umfang, welches Format - dann speichern, teilen oder kopieren.
///
/// [ordnerVorwahl] ist der gerade in der Sammlung gewaehlte Ordner: Wer einen Ordner
/// ansieht und auf "Exportieren" tippt, will meist genau den.
Future<void> zeigeExportBlatt(
  BuildContext context, {
  required List<CollectionEntry> eintraege,
  required List<ScanFolder> ordner,
  String? ordnerVorwahl,
  required double Function(OpCard card) preisVon,
  required int? Function(OpCard card) wahlVon,
  required KartenVersion? Function(OpCard card) versionVon,
  String priceAsOf = '',
  Spiel spiel = Spiel.onePiece,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final wahl = await showModalBottomSheet<({ExportFormat format, String? ordnerId, ExportOrdnung ordnung, ExportAktion aktion})>(
    context: context,
    backgroundColor: kSurface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => _ExportBlatt(eintraege: eintraege, ordner: ordner, ordnerVorwahl: ordnerVorwahl, spiel: spiel),
  );
  if (wahl == null) return;

  String ordnerNameVon(String id) =>
      ordner.firstWhere((f) => f.id == id, orElse: () => const ScanFolder(id: '', name: '—')).name;

  final format = wahl.format;
  final ordnerId = format == ExportFormat.sicherung ? null : wahl.ordnerId;
  // Im Export eines Ordners steht jede Karte unter diesem Ordner, auch wenn sie eigentlich in
  // einem anderen liegt und hier nur mitgefuehrt wird
  final auswahl = ordnerId == null
      ? eintraege
      : [for (final e in eintraege) if (e.liegtIn(ordnerId)) e.mit(ordner: ordnerZuerst(e.ordner, ordnerId))];

  try {
    String? roh;
    if (format == ExportFormat.sicherung) {
      roh = await CollectionStore.exportRaw(spiel: spiel);
      if (roh == null || roh.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('Es gibt noch keine gespeicherte Sammlung zum Sichern.')));
        return;
      }
    }
    final inhalt = exportInhalt(
      format: format,
      eintraege: auswahl,
      preisVon: preisVon,
      wahlVon: wahlVon,
      versionVon: versionVon,
      ordnerNameVon: ordnerNameVon,
      ordnerName: ordnerId == null ? null : ordnerNameVon(ordnerId),
      priceAsOf: priceAsOf,
      sicherungRoh: roh,
      spiel: spiel,
      ordnung: wahl.ordnung,
    );

    switch (wahl.aktion) {
      case ExportAktion.kopieren:
        await Clipboard.setData(ClipboardData(text: inhalt.text));
        messenger.showSnackBar(SnackBar(
          content: Text('${_zeilen(inhalt.text)} Zeilen kopiert – auf Cardmarket unter Wants in eine Liste einfügen.'),
          duration: const Duration(seconds: 5),
        ));
      case ExportAktion.teilen:
        await DateiAblage.teilen(name: inhalt.name, mime: inhalt.mime, inhalt: inhalt.bytes, text: _teilText(format, inhalt, spiel));
      case ExportAktion.speichern:
        final gespeichert = await DateiAblage.inDownloads(name: inhalt.name, mime: inhalt.mime, inhalt: inhalt.bytes);
        if (gespeichert == null) {
          // Android 9 und aelter: kein direkter Download - dann eben teilen
          messenger.showSnackBar(const SnackBar(
            content: Text('Direktes Speichern geht erst ab Android 10 – wähle im Teilen-Dialog, wohin die Datei soll.'),
            duration: Duration(seconds: 5),
          ));
          await DateiAblage.teilen(name: inhalt.name, mime: inhalt.mime, inhalt: inhalt.bytes, text: _teilText(format, inhalt, spiel));
          return;
        }
        messenger.showSnackBar(SnackBar(
          content: Text('Gespeichert in „Download": ${gespeichert.name}'),
          duration: const Duration(seconds: 8),
          persist: false,
          action: SnackBarAction(
            label: 'Öffnen',
            onPressed: () async {
              final ok = await DateiAblage.oeffnen(gespeichert, inhalt.mime);
              if (!ok) {
                messenger.showSnackBar(const SnackBar(
                  content: Text('Keine App zum Öffnen gefunden – die Datei liegt im Ordner „Download".'),
                ));
              }
            },
          ),
        ));
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Export fehlgeschlagen: $e')));
  }
}

int _zeilen(String text) => text.isEmpty ? 0 : '\n'.allMatches(text.trimRight()).length + 1;

String _teilText(ExportFormat format, ExportInhalt inhalt, Spiel spiel) => switch (format) {
      ExportFormat.cardmarket => '${spiel.kurz} Sammlung für Cardmarket: ${kartenZahl(inhalt.karten)}.',
      ExportFormat.wunschliste => inhalt.text,
      ExportFormat.tabelle => '${spiel.kurz} Sammlung: ${kartenZahl(inhalt.karten)}.',
      ExportFormat.sicherung => 'Sicherung der ${spiel.kurz} Sammlung – zum Wiedereinlesen in die App.',
    };

class _ExportBlatt extends StatefulWidget {
  final List<CollectionEntry> eintraege;
  final List<ScanFolder> ordner;
  final String? ordnerVorwahl;
  final Spiel spiel;

  const _ExportBlatt({required this.eintraege, required this.ordner, this.ordnerVorwahl, required this.spiel});

  @override
  State<_ExportBlatt> createState() => _ExportBlattState();
}

class _ExportBlattState extends State<_ExportBlatt> {
  late String? _ordnerId = widget.ordner.any((f) => f.id == widget.ordnerVorwahl) ? widget.ordnerVorwahl : null;
  ExportFormat _format = ExportFormat.cardmarket;
  ExportOrdnung _ordnung = ExportOrdnung.seltenheit;

  int _anzahl(String? ordnerId) =>
      ordnerId == null ? widget.eintraege.length : widget.eintraege.where((e) => e.liegtIn(ordnerId)).length;

  void _fertig(ExportAktion aktion) =>
      Navigator.pop(context, (format: _format, ordnerId: _ordnerId, ordnung: _ordnung, aktion: aktion));

  @override
  Widget build(BuildContext context) {
    final sicherung = _format == ExportFormat.sicherung;
    final anzahl = sicherung ? widget.eintraege.length : _anzahl(_ordnerId);
    final leer = anzahl == 0 && !sicherung;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        // Die Knoepfe stehen fest unter der Auswahl: Mit vier Formaten, Reihenfolge und Hinweis ist das
        // Blatt hoeher als ein Handy, und "Speichern" waere sonst erst nach dem Scrollen zu sehen.
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: _auswahl(sicherung),
            ),
          ),
          const Divider(height: 1, color: kChip),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            child: _knoepfe(anzahl, leer),
          ),
        ]),
      ),
    );
  }

  Widget _auswahl(bool sicherung) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Exportieren', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 14),
              const Text('Was', style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Opacity(
                opacity: sicherung ? 0.45 : 1,
                child: IgnorePointer(
                  ignoring: sicherung,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _umfang(null, 'Ganze Sammlung'),
                      if (widget.ordner.length > 1)
                        for (final f in widget.ordner) _umfang(f.id, f.name),
                    ],
                  ),
                ),
              ),
              if (sicherung)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Die Sicherung enthält immer die ganze Sammlung.',
                      style: TextStyle(fontSize: 11.5, color: kDim)),
                ),
              const SizedBox(height: 14),
              const Text('Format', style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
              RadioGroup<ExportFormat>(
                groupValue: _format,
                onChanged: (f) => setState(() => _format = f ?? _format),
                child: Column(
                  children: [
                    for (final f in ExportFormat.values)
                      RadioListTile<ExportFormat>(
                        value: f,
                        contentPadding: EdgeInsets.zero,
                        activeColor: kGold,
                        title: Text(f.label, style: const TextStyle(fontSize: 14)),
                        subtitle: Text(f.beschreibungFuer(widget.spiel), style: const TextStyle(fontSize: 11.5, color: kDim, height: 1.3)),
                      ),
                  ],
                ),
              ),
              if (!sicherung) ...[
                const SizedBox(height: 8),
                const Text('Reihenfolge', style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final o in ExportOrdnung.values)
                      _chip(o.label, _ordnung == o, () => setState(() => _ordnung = o)),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 8),
                  child: Text(
                      _ordnung == ExportOrdnung.seltenheit
                          ? 'Die seltensten zuerst, darin nach Set und Nummer.'
                          : 'Nach Set und Nummer, wie im Sammelalbum.',
                      style: const TextStyle(fontSize: 11.5, color: kDim)),
                ),
              ],
              if (_format == ExportFormat.cardmarket || _format == ExportFormat.wunschliste)
                Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: kRow, borderRadius: BorderRadius.circular(10)),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 16, color: kDim),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Cardmarket selbst nimmt von privaten Konten keine Datei an. Angebote lädst du '
                          'über TCGPowerTools hoch; eine Wunschliste fügst du als Text unter Wants ein.',
                          style: TextStyle(fontSize: 11.5, color: kDim, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );

  Widget _knoepfe(int anzahl, bool leer) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leer)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text('In diesem Ordner liegen keine Karten.', style: TextStyle(fontSize: 12.5, color: kDim)),
                ),
              Row(
                children: [
                  if (_format == ExportFormat.wunschliste)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: IconButton.filledTonal(
                        tooltip: 'Kopieren',
                        onPressed: leer ? null : () => _fertig(ExportAktion.kopieren),
                        icon: const Icon(Icons.copy, size: 19),
                      ),
                    ),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: leer ? null : () => _fertig(ExportAktion.teilen),
                      icon: const Icon(Icons.share, size: 18),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                      label: const Text('Teilen'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: leer ? null : () => _fertig(ExportAktion.speichern),
                      icon: const Icon(Icons.download, size: 18),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                      label: Text('Speichern (${tausender(anzahl)})'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text('„Speichern" legt die Datei in den Ordner „Download" des Handys.',
                  style: TextStyle(fontSize: 11, color: kDim)),
            ],
          );

  Widget _umfang(String? id, String name) =>
      _chip('$name · ${tausender(_anzahl(id))}', _ordnerId == id, () => setState(() => _ordnerId = id));

  Widget _chip(String text, bool gewaehlt, VoidCallback onTap) => ChoiceChip(
        label: Text(text, style: const TextStyle(fontSize: 12)),
        selected: gewaehlt,
        showCheckmark: false,
        selectedColor: kAccent,
        backgroundColor: kRow,
        side: BorderSide.none,
        labelStyle: TextStyle(color: gewaehlt ? Colors.white : kDim),
        onSelected: (_) => onTap(),
      );
}
