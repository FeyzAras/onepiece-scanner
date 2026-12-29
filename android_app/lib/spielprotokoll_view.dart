import 'package:flutter/material.dart';

import 'geloescht_view.dart' show datumUhrzeit;
import 'line_chart.dart';
import 'meta_ordnung.dart' show prozent;
import 'my_decks.dart';
import 'spielprotokoll.dart';
import 'widgets.dart';

/// Was das Spielprotokoll eines Decks von aussen braucht.
class ProtokollUmgebung {
  final MeineDecks decks;
  final String deckId;

  /// Decknamen, die zu einem Text passen - Leader, Commander oder Decks aus der Meta. Bei leerem
  /// Text das, was man am ehesten antrifft.
  final Iterable<String> Function(String text) suche;

  /// Commander spielt man meist zu viert: mehrere Gegner je Partie.
  final bool mehrere;

  /// Beispiel im Eingabefeld.
  final String beispiel;

  const ProtokollUmgebung({
    required this.decks,
    required this.deckId,
    required this.suche,
    this.mehrere = false,
    required this.beispiel,
  });

  MeinDeck? get deck => decks.deck(deckId);

  /// Alle Partien mit allen eigenen Decks: Wer einen Gegner mit einem Deck trifft, trifft ihn
  /// auch mit dem naechsten.
  List<Partie> get allePartien => [for (final d in decks.decks) ...d.partien];
}

String partienZahl(int n) => n == 1 ? '1 Partie' : '$n Partien';

/// "5 Partien · 60 % gewonnen" fuer die Liste der eigenen Decks. Null ohne Partien.
String? protokollKurz(MeinDeck deck) {
  if (deck.partien.isEmpty) return null;
  final b = Bilanz.von(deck.partien);
  return [partienZahl(b.partien), if (b.quote case final q?) '${prozent(q, stellen: 0)} gewonnen'].join(' · ');
}

/// Satz fuer den Loeschdialog: Mit dem Deck geht auch sein Protokoll.
String protokollGehtMit(MeinDeck deck) =>
    deck.partien.isEmpty ? '' : '\n\nAuch das Spielprotokoll mit ${partienZahl(deck.partien.length)} geht weg.';

/// Kasten im Deck-Editor: eigene Siegquote, eintragen, alles ansehen.
class ProtokollKasten extends StatelessWidget {
  final ProtokollUmgebung umgebung;

  const ProtokollKasten({super.key, required this.umgebung});

  @override
  Widget build(BuildContext context) {
    final partien = umgebung.deck?.partien ?? const [];
    final b = Bilanz.von(partien);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Spielprotokoll', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          if (partien.isEmpty)
            const Text(
              'Trag nach einer Partie Gegner und Ergebnis ein. Daraus wird deine eigene Siegquote, auch je Gegner.',
              style: TextStyle(fontSize: 12, color: kDim, height: 1.35),
            )
          else
            BilanzZeile(bilanz: b),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => PartieBlatt.zeigen(context, umgebung),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Partie eintragen'),
                ),
              ),
              if (partien.isNotEmpty)
                TextButton(
                  onPressed: () => ProtokollSeite.oeffnen(context, umgebung),
                  child: const Text('Alle ansehen'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Quote gross, Siege und Niederlagen klein, darunter der Balken.
class BilanzZeile extends StatelessWidget {
  final Bilanz bilanz;

  const BilanzZeile({super.key, required this.bilanz});

  @override
  Widget build(BuildContext context) {
    final quote = bilanz.quote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(quote == null ? '–' : prozent(quote, stellen: 0),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(width: 12),
            Expanded(
              child: Text('${quote == null ? '' : 'gewonnen\n'}${bilanz.text}',
                  style: const TextStyle(fontSize: 12, color: kDim, height: 1.35)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        FortschrittsBalken(anteil: quote ?? 0),
      ],
    );
  }
}

/// Alle Partien eines Decks: Bilanz, Bilanz je Gegner, Liste.
class ProtokollSeite extends StatefulWidget {
  final ProtokollUmgebung umgebung;

  const ProtokollSeite({super.key, required this.umgebung});

  static void oeffnen(BuildContext context, ProtokollUmgebung umgebung) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProtokollSeite(umgebung: umgebung)));

  @override
  State<ProtokollSeite> createState() => _ProtokollSeiteState();
}

class _ProtokollSeiteState extends State<ProtokollSeite> {
  static const _kurz = 8;
  bool _alleGegner = false;

  ProtokollUmgebung get u => widget.umgebung;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: u.decks,
        builder: (context, _) {
          final deck = u.deck;
          final partien = deck?.partien ?? const <Partie>[];
          return Scaffold(
            backgroundColor: kBg,
            appBar: AppBar(
              backgroundColor: kSurface,
              title: Text('Protokoll · ${deck?.name ?? ''}', style: const TextStyle(fontSize: 16)),
              actions: [
                IconButton(
                  tooltip: 'Partie eintragen',
                  onPressed: deck == null ? null : () => PartieBlatt.zeigen(context, u),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            body: partien.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('Noch keine Partie eingetragen.', style: TextStyle(color: kDim)),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                    itemCount: 1 + partien.length,
                    itemBuilder: (context, i) => i == 0 ? _kopf(partien) : _partie(context, partien[i - 1]),
                  ),
          );
        },
      );

  Widget _kopf(List<Partie> partien) {
    final gegner = bilanzJeGegner(partien);
    final b = Bilanz.von(partien);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BilanzZeile(bilanz: b),
        if (b.unentschieden > 0) ...[
          const SizedBox(height: 5),
          const Text('Unentschieden zählen nicht für die Siegquote.', style: TextStyle(fontSize: 11, color: kDim)),
        ],
        if (gegner.isNotEmpty) ...[
          const SizedBox(height: 22),
          const Text('Gegen', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final g in _alleGegner ? gegner : gegner.take(_kurz)) _gegner(g.name, g.bilanz),
          if (gegner.length > _kurz && !_alleGegner)
            TextButton(
              onPressed: () => setState(() => _alleGegner = true),
              child: Text('Alle ${gegner.length} Gegner zeigen'),
            ),
        ],
        const SizedBox(height: 18),
        Text(partienZahl(partien.length), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _gegner(String name, Bilanz b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                ),
                const SizedBox(width: 8),
                Text(b.quote == null ? '–' : prozent(b.quote!, stellen: 0),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 4),
            FortschrittsBalken(anteil: b.quote ?? 0, hoehe: 4),
            const SizedBox(height: 3),
            // Die Zahl der Partien steht immer dabei: 100 % aus einer Partie sagen wenig
            Text(b.text, style: const TextStyle(fontSize: 11, color: kDim)),
          ],
        ),
      );

  Widget _partie(BuildContext context, Partie p) => InkWell(
        onTap: () => PartieBlatt.zeigen(context, u, partie: p),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_zeichen(p.ergebnis), size: 20, color: _farbe(p.ergebnis)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p.ergebnis.wort}${p.gegner.isEmpty ? '' : ' gegen ${p.gegner.join(', ')}'}',
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.3)),
                    if (p.notiz.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(p.notiz, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                      ),
                    const SizedBox(height: 2),
                    Text(datumUhrzeit(p.am), style: const TextStyle(fontSize: 11, color: kDim)),
                  ],
                ),
              ),
              const Icon(Icons.edit_outlined, size: 16, color: kDim),
            ],
          ),
        ),
      );
}

IconData _zeichen(Ergebnis e) => switch (e) {
      Ergebnis.sieg => Icons.emoji_events_outlined,
      Ergebnis.niederlage => Icons.close,
      Ergebnis.unentschieden => Icons.drag_handle,
    };

Color _farbe(Ergebnis e) => switch (e) {
      Ergebnis.sieg => kOk,
      Ergebnis.niederlage => kAccent,
      Ergebnis.unentschieden => kDim,
    };

/// Blatt zum Eintragen, Aendern und Loeschen einer Partie.
class PartieBlatt extends StatefulWidget {
  final ProtokollUmgebung umgebung;

  /// Null = eine neue Partie.
  final Partie? partie;

  const PartieBlatt({super.key, required this.umgebung, this.partie});

  static Future<void> zeigen(BuildContext context, ProtokollUmgebung umgebung, {Partie? partie}) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final geloescht = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => PartieBlatt(umgebung: umgebung, partie: partie),
    );
    if (geloescht != true || partie == null) return;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('Partie gelöscht'),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'Rückgängig',
          onPressed: () => umgebung.decks.partieSpeichern(umgebung.deckId, partie),
        ),
      ));
  }

  @override
  State<PartieBlatt> createState() => _PartieBlattState();
}

class _PartieBlattState extends State<PartieBlatt> {
  static const _hoechstens = 5;

  late Ergebnis? _ergebnis = widget.partie?.ergebnis;
  late final _notiz = TextEditingController(text: widget.partie?.notiz);
  late final List<TextEditingController> _gegner = [
    for (final g in widget.partie?.gegner ?? const <String>[]) TextEditingController(text: g),
  ];
  final List<FocusNode> _fokus = [];

  /// Zu welchem Feld die Vorschlaege gehoeren.
  int _aktiv = 0;

  ProtokollUmgebung get u => widget.umgebung;

  @override
  void initState() {
    super.initState();
    if (_gegner.isEmpty) _gegner.add(TextEditingController());
    for (var i = 0; i < _gegner.length; i++) {
      _fokusAnlegen();
    }
  }

  void _fokusAnlegen() {
    final knoten = FocusNode();
    knoten.addListener(() {
      if (knoten.hasFocus && mounted) setState(() => _aktiv = _fokus.indexOf(knoten));
    });
    _fokus.add(knoten);
  }

  @override
  void dispose() {
    _notiz.dispose();
    for (final c in _gegner) {
      c.dispose();
    }
    for (final f in _fokus) {
      f.dispose();
    }
    super.dispose();
  }

  void _weitererGegner() {
    setState(() {
      _gegner.add(TextEditingController());
      _fokusAnlegen();
      _aktiv = _gegner.length - 1;
    });
    _fokus.last.requestFocus();
  }

  void _speichern(Ergebnis ergebnis) {
    u.decks.partieSpeichern(
      u.deckId,
      Partie(
        am: widget.partie?.am ?? Partie.jetzt(),
        gegner: [
          for (final c in _gegner)
            if (c.text.trim().isNotEmpty) c.text.trim(),
        ],
        ergebnis: ergebnis,
        notiz: _notiz.text.trim(),
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ergebnis = _ergebnis, partie = widget.partie;
    final text = _gegner[_aktiv].text;
    final vorschlaege = gegnerVorschlaege(
      text: text,
      frueher: u.allePartien,
      weitere: u.suche(text.trim()),
      ohne: [for (final c in _gegner) if (c.text.trim().isNotEmpty) c.text],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(partie == null ? 'Partie eintragen' : 'Partie ändern',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text([u.deck?.name ?? '', if (partie != null) datumUhrzeit(partie.am)].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: kDim)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [
                  for (final e in Ergebnis.values)
                    ChoiceChip(
                      avatar: Icon(_zeichen(e), size: 17, color: ergebnis == e ? const Color(0xFF241A00) : _farbe(e)),
                      label: Text(e.wort,
                          style: TextStyle(fontSize: 13, color: ergebnis == e ? const Color(0xFF241A00) : Colors.white)),
                      selected: ergebnis == e,
                      showCheckmark: false,
                      selectedColor: kGold,
                      backgroundColor: kRow,
                      side: BorderSide.none,
                      onSelected: (_) => setState(() => _ergebnis = e),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(u.mehrere ? 'Decks der Gegner' : 'Deck des Gegners', style: const TextStyle(fontSize: 13)),
              for (var i = 0; i < _gegner.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _feld(_gegner[i], u.beispiel, fokus: _fokus[i], schluessel: 'gegner-$i'),
                ),
              if (vorschlaege.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final v in vorschlaege)
                        ActionChip(
                          label: Text(v, style: const TextStyle(fontSize: 12)),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: kRow,
                          side: BorderSide.none,
                          onPressed: () => setState(() {
                            _gegner[_aktiv].value = TextEditingValue(
                              text: v,
                              selection: TextSelection.collapsed(offset: v.length),
                            );
                          }),
                        ),
                    ],
                  ),
                ),
              if (u.mehrere && _gegner.length < _hoechstens && _gegner.last.text.trim().isNotEmpty)
                TextButton.icon(
                  onPressed: _weitererGegner,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Weiterer Gegner'),
                ),
              const SizedBox(height: 14),
              const Text('Notiz', style: TextStyle(fontSize: 13)),
              const SizedBox(height: 6),
              _feld(_notiz, 'z. B. zu wenig Karten gezogen', zeilen: 3, schluessel: 'notiz'),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        if (partie != null) u.decks.partieLoeschen(u.deckId, partie.am);
                        Navigator.pop(context, partie != null);
                      },
                      child: Text(partie == null ? 'Abbrechen' : 'Löschen'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: ergebnis == null ? null : () => _speichern(ergebnis),
                      child: const Text('Speichern'),
                    ),
                  ),
                ],
              ),
              if (ergebnis == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Wähl oben das Ergebnis. Gegner und Notiz sind freiwillig.',
                      style: TextStyle(fontSize: 11, color: kDim)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _feld(TextEditingController c, String hinweis, {FocusNode? fokus, int zeilen = 1, required String schluessel}) =>
      TextField(
        key: ValueKey(schluessel),
        controller: c,
        focusNode: fokus,
        minLines: 1,
        maxLines: zeilen,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hinweis,
          hintStyle: const TextStyle(fontSize: 13, color: kDim),
          filled: true,
          fillColor: kRow,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
      );
}
