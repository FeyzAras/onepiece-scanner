import 'package:flutter/material.dart';

import 'anzahl_blatt.dart';
import 'auswahl_teile.dart';
import 'card_model.dart';
import 'my_decks.dart';
import 'widgets.dart';

/// Karten eines Decks markieren und in ein anderes kopieren oder verschieben (seit v0.24).
///
/// Gemeinsam fuer beide Deck-Editoren. Gesperrt wird nichts: Was ins Zieldeck nicht passt, steht
/// dabei, und dessen Regelpruefung nennt es ohnehin.
mixin DeckAuswahl<T extends StatefulWidget> on State<T> {
  MeineDecks get decks;
  String get deckId;
  OpCard? karteVon(String id);

  /// Darf die Karte nach den Regeln in dieses Deck? Bei unbekannten Karten: ja.
  bool passtIn(MeinDeck ziel, String id);

  /// Woran man ein Deck in der Zielliste erkennt, z.B. "Modern · 45/60 Karten".
  String deckStand(MeinDeck deck);

  /// Die markierten Karten nach ID. Null = es wird nicht ausgewaehlt.
  Set<String>? _auswahl;

  bool get waehltAus => _auswahl != null;

  void auswahlStarten([String? id]) {
    // Ein Hinweis laege sonst genau ueber "Verschieben" und "Kopieren"
    ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
    setState(() => _auswahl = {?id});
  }

  void auswahlBeenden() => setState(() => _auswahl = null);

  void _umschalten(String id) {
    final bisher = _auswahl;
    if (bisher == null) return auswahlStarten(id);
    setState(() => _auswahl = bisher.contains(id) ? ({...bisher}..remove(id)) : {...bisher, id});
  }

  /// Was markiert und noch im Deck ist, in der Reihenfolge des Decks.
  Map<String, int> _markierte(MeinDeck deck) =>
      {for (final e in deck.karten.entries) if (_auswahl?.contains(e.key) ?? false) e.key: e.value};

  // ------------------------------------------------------------------ Bausteine fuer den Editor

  /// "Zurück" beendet erst die Auswahl, dann den Editor.
  Widget mitAuswahl(Widget kind) => PopScope(
        canPop: !waehltAus,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) auswahlBeenden();
        },
        child: kind,
      );

  PreferredSizeWidget auswahlKopf(MeinDeck deck) {
    final anzahl = _markierte(deck).length, alle = anzahl == deck.karten.length;
    return AppBar(
      backgroundColor: kSurface,
      leading: IconButton(onPressed: auswahlBeenden, tooltip: 'Auswahl beenden', icon: const Icon(Icons.close)),
      title: Text(anzahl == 0 ? 'Karten antippen' : '$anzahl ausgewählt', style: const TextStyle(fontSize: 17)),
      actions: [
        TextButton(
          onPressed: () => setState(() => _auswahl = alle ? {} : {...deck.karten.keys}),
          child: Text(alle ? 'Keine' : 'Alle'),
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget auswahlFuss(MeinDeck deck) {
    final markierte = _markierte(deck);
    Widget knopf(IconData icon, String text, {required bool verschieben}) => Expanded(
          child: FilledButton.tonalIcon(
            onPressed: markierte.isEmpty ? null : () => _uebertragen(markierte, verschieben: verschieben),
            icon: Icon(icon, size: 18),
            style: FilledButton.styleFrom(
              backgroundColor: kChip,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(46),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            label: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        );
    return Material(
      color: kSurface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          child: Row(
            children: [
              knopf(Icons.drive_file_move_outlined, 'Verschieben', verschieben: true),
              const SizedBox(width: 8),
              knopf(Icons.copy_all_outlined, 'Kopieren', verschieben: false),
            ],
          ),
        ),
      ),
    );
  }

  /// Die Knoepfe ueber der Kartenliste.
  Widget kartenKnoepfe(MeinDeck deck, {required VoidCallback onHinzufuegen}) => Row(
        children: [
          Expanded(
            flex: 3,
            child: FilledButton.tonalIcon(
              onPressed: onHinzufuegen,
              icon: const Icon(Icons.add, size: 18),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
              label: const Text('Karten hinzufügen', maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (deck.karten.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: auswahlStarten,
                icon: const Icon(Icons.checklist, size: 18),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                label: const Text('Auswählen', maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ],
      );

  /// Macht eine Kartenzeile markierbar: lange druecken beginnt die Auswahl, danach genuegt Tippen.
  Widget markierbar(String id, Widget zeile) => InkWell(
        key: ValueKey('deckkarte-$id'),
        borderRadius: BorderRadius.circular(8),
        onTap: waehltAus ? () => _umschalten(id) : null,
        onLongPress: () => _umschalten(id),
        // Beim Auswaehlen gehoert die ganze Zeile dem Haken, auch das Kartenbild
        child: waehltAus ? IgnorePointer(child: zeile) : zeile,
      );

  /// Rechts in der Zeile, solange ausgewaehlt wird - statt Minus und Plus.
  Widget auswahlHaken(String id, int anzahl) {
    final an = _auswahl?.contains(id) ?? false;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$anzahl', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(width: 12),
          Icon(an ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 22, color: an ? kGold : kDim, semanticLabel: an ? 'ausgewählt' : 'nicht ausgewählt'),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Ablauf

  Future<void> _uebertragen(Map<String, int> karten, {required bool verschieben}) async {
    final ziel = await _zielFragen(karten, verschieben: verschieben);
    if (ziel == null || !mounted) return;

    // Ein neues Deck bekommt Format und Leader von diesem - darin passt alles wie bisher
    final fremd = {for (final id in karten.keys) if (ziel.deck != null && !passtIn(ziel.deck!, id)) id};
    var gewaehlt = karten;
    if (fremd.isNotEmpty || karten.values.any((n) => n > 1)) {
      final antwort = await AnzahlBlatt.zeigen(
        context,
        AnzahlBlatt<void>(
          titel: ziel.deck == null ? 'In ein neues Deck' : 'Nach „${ziel.deck!.name}"',
          hinweis: verschieben
              ? 'Sie verlassen dieses Deck.'
              : 'In diesem Deck bleiben sie. Deine Sammlung ändert sich nicht.',
          posten: [
            for (final MapEntry(key: id, value: n) in karten.entries)
              AnzahlPosten(
                karte: karteVon(id),
                name: karteVon(id)?.name ?? id,
                unten: '${karteVon(id)?.baseId ?? 'unbekannte Karte'} · $n im Deck',
                zusatz: fremd.contains(id) ? 'passt nicht in dieses Deck' : '',
                anzahl: n,
                // Was nicht passt, muss sich auch einzeln abwaehlen lassen
                waehlbar: n > 1 || fremd.contains(id),
              ),
          ],
          antworten: [
            AnzahlAntwort(
                wert: null, text: (n) => '${_karten(n)} ${verschieben ? 'verschieben' : 'kopieren'}'),
          ],
        ),
      );
      if (antwort == null || !mounted) return;
      gewaehlt = {for (final (i, id) in karten.keys.indexed) if (antwort.anzahl[i] > 0) id: antwort.anzahl[i]};
    }

    // Das neue Deck entsteht erst jetzt: Wer vorher abbricht, behaelt kein leeres zurueck
    var zielId = ziel.deck?.id;
    if (zielId == null) {
      final name = await deckNameFragen(context, titel: 'Neues Deck', knopf: 'Anlegen');
      final hier = decks.deck(deckId);
      if (name == null || hier == null || !mounted) return;
      zielId = decks.anlegen(name: name, leaderId: hier.leaderId, partnerId: hier.partnerId, format: hier.format);
    }

    final umzug = decks.uebertragen(von: deckId, nach: zielId, karten: gewaehlt, verschieben: verschieben);
    if (!mounted) return;
    auswahlBeenden();
    final name = decks.deck(zielId)?.name ?? '';
    final was = gewaehlt.length == 1
        ? '${umzug.anzahl}× ${karteVon(gewaehlt.keys.first)?.name ?? gewaehlt.keys.first}'
        : _karten(umzug.anzahl);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(umzug.anzahl == 0
            ? 'In „$name" ist kein Platz mehr für diese Karte.'
            : '$was nach „$name" ${verschieben ? 'verschoben' : 'kopiert'}'),
        duration: const Duration(seconds: 6),
        persist: false,
        action: umzug.anzahl == 0
            ? null
            : SnackBarAction(
                label: 'Rückgängig',
                onPressed: () {
                  umzug.zurueck();
                  // Ein eigens angelegtes Deck verschwindet wieder, wenn sonst nichts darin ist
                  if (ziel.deck == null && (decks.deck(zielId!)?.karten.isEmpty ?? false)) decks.loeschen(zielId);
                },
              ),
      ));
  }

  static String _karten(int n) => n == 1 ? '1 Karte' : '$n Karten';

  /// Fragt nach dem Zieldeck. Ein Ergebnis ohne Deck heisst: in ein neues.
  Future<({MeinDeck? deck})?> _zielFragen(Map<String, int> karten, {required bool verschieben}) {
    String unten(MeinDeck d) {
      final fremd = karten.keys.where((id) => !passtIn(d, id)).length;
      return [
        deckStand(d),
        if (fremd > 0) fremd == 1 ? '1 davon passt nicht' : '$fremd davon passen nicht',
      ].join(' · ');
    }

    return zeigeWahlBlatt<({MeinDeck? deck})>(
      context,
      verschieben ? 'Wohin verschieben?' : 'Wohin kopieren?',
      (ctx) => [
        for (final d in decks.decks)
          if (d.id != deckId)
            WahlZeile(
              key: ValueKey('zieldeck-${d.id}'),
              vorne: const Icon(Icons.style_outlined, size: 20, color: kGold),
              titel: d.name,
              unten: unten(d),
              onTap: () => Navigator.pop(ctx, (deck: d)),
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: FilledButton.tonalIcon(
            onPressed: () => Navigator.pop(ctx, (deck: null)),
            icon: const Icon(Icons.add, size: 18),
            style: FilledButton.styleFrom(
              backgroundColor: kChip,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(46),
            ),
            label: const Text('In ein neues Deck'),
          ),
        ),
      ],
    );
  }

  /// Legt eine Kopie des ganzen Decks an. [oeffnen] zeigt sie anstelle dieses Editors.
  void duplizieren(void Function(String id) oeffnen) {
    final id = decks.duplizieren(deckId);
    if (id == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Kopie angelegt. Was du jetzt änderst, betrifft nur sie.'),
        duration: Duration(seconds: 4),
      ));
    oeffnen(id);
  }
}

/// Fragt nach einem Decknamen. Null, wenn abgebrochen oder leer.
Future<String?> deckNameFragen(
  BuildContext context, {
  required String titel,
  String vorschlag = '',
  String knopf = 'Speichern',
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(titel: titel, vorschlag: vorschlag, knopf: knopf),
  );
  return name == null || name.isEmpty ? null : name;
}

class _NameDialog extends StatefulWidget {
  final String titel, vorschlag, knopf;
  const _NameDialog({required this.titel, required this.vorschlag, required this.knopf});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _feld = TextEditingController(text: widget.vorschlag);

  @override
  void dispose() {
    _feld.dispose();
    super.dispose();
  }

  void _fertig() => Navigator.pop(context, _feld.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: kSurface,
        title: Text(widget.titel),
        content: TextField(
          controller: _feld,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Name'),
          onSubmitted: (_) => _fertig(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Abbrechen')),
          ListenableBuilder(
            listenable: _feld,
            builder: (_, _) => FilledButton(
              onPressed: _feld.text.trim().isEmpty ? null : _fertig,
              child: Text(widget.knopf),
            ),
          ),
        ],
      );
}
