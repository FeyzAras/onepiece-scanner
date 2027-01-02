import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ausgaben_wahl.dart';
import 'card_model.dart';
import 'collection_store.dart';
import 'druck_karte.dart';
import 'spiel.dart';
import 'widgets.dart';

/// Karten im Katalog finden - nach Name, Nummer, Set, Seltenheit, Produkt oder Motiv.
///
/// Gross-/Kleinschreibung und Satzzeichen zaehlen nicht: "edward newgate" findet
/// "Edward.Newgate", "op17040" findet OP17-040. Mehrere Woerter muessen alle passen -
/// "newgate sp" findet die SP-Karte, "zoro op01" die Zoros aus OP01.
class KartenSuche {
  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9äöüß]+'), ' ').trim();
  static String _kompakt(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Einmal je Karte gebaut - sonst bei jedem Tastendruck 5.000 Texte neu.
  static final _cache = Expando<String>('suchtext');

  /// Der Text, in dem gesucht wird.
  static String suchtext(OpCard k) => _cache[k] ??= _baueSuchtext(k);

  static String _baueSuchtext(OpCard k) => [
        _norm(k.name),
        _norm(k.id),
        _kompakt(k.baseId),
        _kompakt(k.id),
        k.setCode.toLowerCase(),
        // Set des Produkts: "op18" findet auch die SP-Karten aus dem OP-18-Display
        for (final s in k.produktSets) s.toLowerCase(),
        _norm(k.rarity),
        _norm(k.cardType),
        _norm(k.produkt ?? ''),
        k.motivName.toLowerCase(),
        if (k.alt) 'alt art alt-art',
        if (k.jpOnly) 'japanisch',
      ].join(' ');

  static List<String> _woerter(String anfrage) => _norm(anfrage).split(' ').where((w) => w.isNotEmpty).toList();

  static bool passt(OpCard k, String anfrage) {
    final woerter = _woerter(anfrage);
    if (woerter.isEmpty) return true;
    final text = suchtext(k);
    return woerter.every(text.contains);
  }

  /// Treffer, die besten zuerst: exakte Nummer, dann Name beginnt mit der Anfrage, dann
  /// Name enthaelt sie, dann der Rest - jeweils nach Nummer und Motiv.
  static List<OpCard> suchen(List<OpCard> katalog, String anfrage, {int max = 150}) {
    final woerter = _woerter(anfrage);
    if (woerter.isEmpty) return const [];
    final kompakt = _kompakt(anfrage);
    final ganz = _norm(anfrage);

    int rang(OpCard k) {
      if (kompakt == _kompakt(k.baseId) || kompakt == _kompakt(k.id)) return 0;
      final name = _norm(k.name);
      if (name.startsWith(ganz)) return 1;
      if (name.contains(ganz)) return 2;
      return 3;
    }

    final treffer = [
      for (final k in katalog)
        if (woerter.every(suchtext(k).contains)) (karte: k, rang: rang(k)),
    ];
    treffer.sort((a, b) {
      final r = a.rang.compareTo(b.rang);
      if (r != 0) return r;
      final n = a.karte.baseId.compareTo(b.karte.baseId);
      return n != 0 ? n : a.karte.motivIndex.compareTo(b.karte.motivIndex);
    });
    return [for (final t in treffer.take(max)) t.karte];
  }
}

/// Karte suchen und von Hand in die Sammlung aufnehmen - fuer Karten, die sich nicht
/// scannen lassen, oder wer lieber tippt.
class KarteHinzufuegenSeite extends StatefulWidget {
  final List<OpCard> katalog;
  final List<ScanFolder> ordner;
  final String aktiverOrdner;
  final double Function(OpCard card) preisVon;
  final Spiel spiel;

  /// Fuer Spiele mit vielen Ausgaben: Die Liste zeigt jede Karte einmal, und nach dem Antippen
  /// waehlt man die Ausgabe. Null = jedes Motiv steht einzeln da, wie bei One Piece.
  final SpielKatalog? spielKatalog;
  final int Function(OpCard card)? besitzVon;

  /// Nimmt [anzahl] Exemplare in [ordnerId] auf.
  final void Function(OpCard karte, int anzahl, String ordnerId) onHinzufuegen;

  const KarteHinzufuegenSeite({
    super.key,
    this.spiel = Spiel.onePiece,
    this.spielKatalog,
    this.besitzVon,
    required this.katalog,
    required this.ordner,
    required this.aktiverOrdner,
    required this.preisVon,
    required this.onHinzufuegen,
  });

  static Future<void> oeffnen(
    BuildContext context, {
    Spiel spiel = Spiel.onePiece,
    SpielKatalog? spielKatalog,
    int Function(OpCard card)? besitzVon,
    required List<OpCard> katalog,
    required List<ScanFolder> ordner,
    required String aktiverOrdner,
    required double Function(OpCard card) preisVon,
    required void Function(OpCard karte, int anzahl, String ordnerId) onHinzufuegen,
  }) =>
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => KarteHinzufuegenSeite(
          spiel: spiel,
          spielKatalog: spielKatalog,
          besitzVon: besitzVon,
          katalog: katalog,
          ordner: ordner,
          aktiverOrdner: aktiverOrdner,
          preisVon: preisVon,
          onHinzufuegen: onHinzufuegen,
        ),
      ));

  @override
  State<KarteHinzufuegenSeite> createState() => _KarteHinzufuegenSeiteState();
}

class _KarteHinzufuegenSeiteState extends State<KarteHinzufuegenSeite> {
  String _anfrage = '';
  late String _ordner = widget.ordner.any((f) => f.id == widget.aktiverOrdner)
      ? widget.aktiverOrdner
      : (widget.ordner.isEmpty ? CollectionStore.defaultFolderId : widget.ordner.first.id);

  Timer? _verzoegerung;

  @override
  void dispose() {
    _verzoegerung?.cancel();
    super.dispose();
  }

  /// One Piece rechnet sofort. Bei 34.000 Magic-Karten wartet die Suche eine kurze Tipp-Pause ab.
  void _anfrageGeaendert(String v) {
    if (widget.spielKatalog == null) {
      setState(() => _anfrage = v);
      return;
    }
    _verzoegerung?.cancel();
    _verzoegerung = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _anfrage = v);
    });
  }

  String? _gesuchtFuer;
  List<OpCard> _gefunden = const [];

  List<OpCard> get _treffer {
    if (_gesuchtFuer != _anfrage) {
      _gesuchtFuer = _anfrage;
      _gefunden = widget.spielKatalog?.suchen(_anfrage) ?? KartenSuche.suchen(widget.katalog, _anfrage);
    }
    return _gefunden;
  }

  @override
  Widget build(BuildContext context) {
    final treffer = _treffer;
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kSurface,
        title: const Text('Karte hinzufügen', style: TextStyle(fontSize: 17)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: TextField(
              autofocus: true,
              onChanged: _anfrageGeaendert,
              decoration: InputDecoration(
                hintText: widget.spiel.sucheKurz,
                prefixIcon: const Icon(Icons.search, size: 19, color: kDim),
                filled: true,
                fillColor: kRow,
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
          ),
          if (_anfrage.trim().isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                widget.spiel.sucheHilfe,
                textAlign: TextAlign.center,
                style: const TextStyle(color: kDim, fontSize: 13, height: 1.5),
              ),
            )
          else if (treffer.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Keine Karte gefunden.', style: TextStyle(color: kDim)),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  treffer.length >= 150 ? 'Mehr als 150 Treffer – genauer suchen' : '${treffer.length} Treffer',
                  style: const TextStyle(fontSize: 11.5, color: kDim),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 24),
                itemCount: treffer.length,
                itemBuilder: (context, i) => _zeile(treffer[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _zeile(OpCard k) {
    final preis = widget.preisVon(k);
    final ausgaben = widget.spielKatalog != null && k is DruckKarte ? k.karte.drucke.length : 1;
    return InkWell(
      onTap: () => _hinzufuegen(k),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            GestureDetector(onTap: () => FullScreenCard.show(context, k), child: CardImage(card: k, width: 44)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(k.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  if (k.nameDe != null)
                    Text(k.nameDe!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kDim)),
                  if (widget.spielKatalog == null)
                    Text('${k.baseId} · ${k.motivName} · ${k.rarity}', style: const TextStyle(fontSize: 11.5, color: kDim))
                  else
                    Text('${k.typText}${ausgaben > 1 ? ' · $ausgaben Ausgaben' : ' · ${k.baseId}'}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kDim)),
                  if (k.produkt != null && ausgaben == 1)
                    Text(k.produkt!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: kDim)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(preis > 0 ? formatEuro(preis) : '–', style: const TextStyle(fontSize: 12.5, color: kGold, fontWeight: FontWeight.w600)),
            const SizedBox(width: 4),
            const Icon(Icons.add_circle_outline, color: kDim, size: 22),
          ],
        ),
      ),
    );
  }

  /// Anzahl und Ordner waehlen, dann aufnehmen. Die Seite bleibt offen - wer mehrere Karten
  /// von Hand eintraegt, sucht gleich die naechste.
  Future<void> _hinzufuegen(OpCard gesucht) async {
    var k = gesucht;
    final spielKatalog = widget.spielKatalog;
    if (spielKatalog != null && k is DruckKarte && (k.karte.drucke.length > 1 || k.fassungen == 3)) {
      final ausgabe = await AusgabenWahl.zeigen(
        context,
        karte: k,
        preisVon: widget.preisVon,
        besitzVon: widget.besitzVon ?? (_) => 0,
        foilVon: spielKatalog.foilVon,
      );
      if (ausgabe == null || !mounted) return;
      k = ausgabe;
    }
    final wahl = await anzahlUndOrdnerWaehlen(context, karte: k, ordner: widget.ordner, vorschlag: _ordner);
    if (wahl == null || !mounted) return;
    setState(() => _ordner = wahl.ordner);
    widget.onHinzufuegen(k, wahl.anzahl, wahl.ordner);
  }
}

/// Blatt "Anzahl und Ordner" vor dem Aufnehmen einer Karte. Null bei Abbruch.
///
/// Gemeinsam fuer die Seite "Karte hinzufuegen" und die Kartendetails im Reiter "Karten".
Future<({int anzahl, String ordner})?> anzahlUndOrdnerWaehlen(
  BuildContext context, {
  required OpCard karte,
  required List<ScanFolder> ordner,
  required String vorschlag,
}) async {
  final k = karte;
  int? anzahl = 1;
  var gewaehlt = ordner.any((f) => f.id == vorschlag)
      ? vorschlag
      : (ordner.isEmpty ? CollectionStore.defaultFolderId : ordner.first.id);
  final ok = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: kSurface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setze) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CardImage(card: k, width: 70),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(k.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        Text(k.kurzzeile, style: const TextStyle(fontSize: 12, color: kDim)),
                        if (k.produkt != null) Text(k.produkt!, style: const TextStyle(fontSize: 11.5, color: kDim)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('Anzahl', style: TextStyle(fontSize: 14)),
                  const Spacer(),
                  _AnzahlFeld(onAnzahl: (n) => setze(() => anzahl = n)),
                ],
              ),
              if (ordner.length > 1)
                Row(
                  children: [
                    const Text('Ordner', style: TextStyle(fontSize: 14)),
                    const Spacer(),
                    DropdownButton<String>(
                      value: gewaehlt,
                      dropdownColor: kRow,
                      underline: const SizedBox.shrink(),
                      style: const TextStyle(fontSize: 14, color: kGold),
                      items: [for (final f in ordner) DropdownMenuItem(value: f.id, child: Text(f.name))],
                      onChanged: (v) => setze(() => gewaehlt = v ?? gewaehlt),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: anzahl == null ? null : () => Navigator.pop(ctx, true),
                  icon: const Icon(Icons.add),
                  label: Text(anzahl == null ? 'Hinzufügen' : '${tausender(anzahl!)}× hinzufügen'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  final n = anzahl;
  if (ok != true || n == null) return null;
  return (anzahl: n, ordner: gewaehlt);
}

/// Anzahl zum Tippen, daneben Minus und Plus. Beginnt bei 1. Meldet null, solange im Feld nichts
/// Brauchbares steht.
class _AnzahlFeld extends StatefulWidget {
  final ValueChanged<int?> onAnzahl;

  const _AnzahlFeld({required this.onAnzahl});

  @override
  State<_AnzahlFeld> createState() => _AnzahlFeldState();
}

class _AnzahlFeldState extends State<_AnzahlFeld> {
  static const _hoechstens = 9999;

  final _text = TextEditingController(text: '1');

  int? get _anzahl => switch (int.tryParse(_text.text)) { final int n when n > 0 => n, _ => null };

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _setzen(int n) {
    _text.text = '$n';
    setState(() {});
    widget.onAnzahl(n);
  }

  @override
  Widget build(BuildContext context) {
    final n = _anzahl;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Eine weniger',
          onPressed: n != null && n > 1 ? () => _setzen(n - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 64,
          child: TextField(
            controller: _text,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(
              isDense: true,
              filled: true,
              fillColor: kRow,
              contentPadding: EdgeInsets.symmetric(vertical: 9),
              border: OutlineInputBorder(borderSide: BorderSide.none),
            ),
            onTap: () => _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length),
            onChanged: (_) {
              setState(() {});
              widget.onAnzahl(_anzahl);
            },
          ),
        ),
        IconButton(
          tooltip: 'Eine mehr',
          onPressed: (n ?? 0) < _hoechstens ? () => _setzen((n ?? 0) + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
