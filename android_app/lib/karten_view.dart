import 'dart:async';

import 'package:flutter/material.dart';

import 'card_model.dart';
import 'karten_details.dart';
import 'karten_katalog.dart';
import 'spiel.dart';
import 'widgets.dart';

/// Reiter "Karten": der ganze Katalog zum Stoebern - suchen, eingrenzen, sortieren.
///
/// "op18" zeigt alle Karten aus OP18 (auch die SP-Karten aus dem Display), "Preis ↑"
/// sortiert sie nach Cardmarket-Trendpreis. Filter fuer Seltenheit, Farbe, Typ, Motiv,
/// Besitz und eine Preisspanne.
class KartenView extends StatefulWidget {
  final KartenUmgebung umgebung;

  /// Nur sichtbar neu rechnen: Der Reiter wird auch im Hintergrund aufgebaut, und bei Magic
  /// waeren das nach jedem Scan 100.000 Karten.
  final bool aktiv;

  const KartenView({super.key, required this.umgebung, this.aktiv = true});

  @override
  State<KartenView> createState() => KartenViewState();
}

class KartenViewState extends State<KartenView> {
  final TextEditingController _suche = TextEditingController();
  final ScrollController _scroll = ScrollController();
  Timer? _verzoegerung;

  KatalogFilter _filter = const KatalogFilter();
  KatalogSortierung _sortierung = KatalogSortierung.nummer;

  List<OpCard> _ergebnis = const [];
  int? _ergebnisFuer;

  KartenUmgebung get u => widget.umgebung;

  @override
  void dispose() {
    _verzoegerung?.cancel();
    _suche.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Von aussen ein Set zeigen, etwa aus der Uebersicht.
  void zeigeSet(String code) {
    _setzeFilter(_filter.mit(set: code));
  }

  void _setzeFilter(KatalogFilter neu) {
    setState(() => _filter = neu);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Erst rechnen, wenn das Tippen kurz ruht - 5.000 Karten bei jedem Buchstaben sind spuerbar.
  void _sucheGeaendert(String text) {
    _verzoegerung?.cancel();
    _verzoegerung = Timer(const Duration(milliseconds: 220), () {
      if (mounted) _setzeFilter(_filter.mit(suche: text));
    });
  }

  List<OpCard> get _treffer {
    final signatur = Object.hash(identityHashCode(_filter), _sortierung, u.katalog.length, u.stand);
    if (_ergebnisFuer != signatur && widget.aktiv) {
      _ergebnis = KartenKatalog.anwenden(
        u.katalog,
        _filter,
        _sortierung,
        preisVon: u.preisVon,
        besitzVon: u.besitzVon,
        sucht: u.sucheNach?.call(_filter.suche),
      );
      _ergebnisFuer = signatur;
    }
    return _ergebnis;
  }

  @override
  Widget build(BuildContext context) {
    final treffer = _treffer;
    return Column(
      children: [
        _kopf(treffer.length),
        Expanded(
          child: treffer.isEmpty
              ? _leer()
              : Scrollbar(
                  controller: _scroll,
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                    itemExtent: 76,
                    itemCount: treffer.length,
                    itemBuilder: (context, i) => _zeile(treffer[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _kopf(int anzahl) {
    return Container(
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 10, left: 14, right: 14, bottom: 8),
      color: kSurface,
      child: Column(
        children: [
          Row(
            children: [
              const Text('Karten', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const Spacer(),
              Text(
                _filter.leer ? '${tausender(u.katalog.length)} Karten' : '${tausender(anzahl)} von ${tausender(u.katalog.length)}',
                style: const TextStyle(fontSize: 12.5, color: kDim),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _suche,
            onChanged: _sucheGeaendert,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: u.spiel.istOnePiece ? 'Name, Nummer, Set – z. B. „op18" oder „zoro"' : u.spiel.sucheKurz,
              hintStyle: const TextStyle(color: kDim, fontSize: 14),
              prefixIcon: const Icon(Icons.search, size: 19, color: kDim),
              suffixIcon: _suche.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Suche leeren',
                      icon: const Icon(Icons.close, size: 18, color: kDim),
                      onPressed: () {
                        _suche.clear();
                        _verzoegerung?.cancel();
                        _setzeFilter(_filter.mit(suche: ''));
                      },
                    ),
              filled: true,
              fillColor: kRow,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 8),
          // Umbrechen statt seitlich scrollen: Sortieren und Filter muessen immer zu sehen sein,
          // auch bei grosser Schrift
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _knopf(
                  icon: Icons.sort,
                  text: _sortierung.kurz,
                  aktiv: _sortierung != KatalogSortierung.nummer,
                  onTap: _sortierungWaehlen,
                  tooltip: 'Sortieren',
                ),
                _knopf(
                  icon: Icons.layers_outlined,
                  text: _filter.set ?? 'Alle Sets',
                  aktiv: _filter.set != null,
                  onTap: _setWaehlen,
                  tooltip: 'Set wählen',
                  onLoeschen: _filter.set == null ? null : () => _setzeFilter(_filter.mit(setLoeschen: true)),
                ),
                _knopf(
                  icon: Icons.tune,
                  text: _filter.anzahlFilter == 0 ? 'Filter' : 'Filter · ${_filter.anzahlFilter}',
                  aktiv: _filter.anzahlFilter > 0,
                  onTap: _filterOeffnen,
                  tooltip: 'Seltenheit, Farbe, Typ, Preis …',
                ),
                if (_filter.anzahlFilter > 0)
                  TextButton(
                    onPressed: () => _setzeFilter(_filter.ohneFilter()),
                    child: const Text('Filter löschen', style: TextStyle(fontSize: 12, color: kDim)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _knopf({
    required IconData icon,
    required String text,
    required bool aktiv,
    required VoidCallback onTap,
    required String tooltip,
    VoidCallback? onLoeschen,
  }) {
    final vorne = aktiv ? const Color(0xFF241A00) : kDim;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Tooltip(
        message: tooltip,
        child: InputChip(
          avatar: Icon(icon, size: 15, color: vorne),
          label: Text(text, style: TextStyle(fontSize: 12, color: vorne)),
          selected: aktiv,
          showCheckmark: false,
          selectedColor: kGold,
          backgroundColor: kRow,
          side: BorderSide.none,
          onPressed: onTap,
          onDeleted: onLoeschen,
          deleteIcon: Icon(Icons.close, size: 14, color: vorne),
        ),
      ),
    );
  }

  Widget _leer() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Keine Karte passt zu Suche und Filtern.',
                  textAlign: TextAlign.center, style: TextStyle(color: kDim, fontSize: 13.5)),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () {
                  _suche.clear();
                  _setzeFilter(const KatalogFilter());
                },
                child: const Text('Alles zurücksetzen'),
              ),
            ],
          ),
        ),
      );

  Widget _zeile(OpCard k) {
    final preis = u.preisVon(k);
    final besitz = u.besitzVon(k);
    final unten = k.setCode == _filter.set || _filter.set == null
        ? (k.produkt ?? u.setName(k.setCode))
        : 'aus ${k.produkt ?? _filter.set}';
    return InkWell(
      onTap: () => KartenDetails.zeigen(context, k, u),
      onLongPress: () => FullScreenCard.show(context, k),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            CardImage(card: k, width: 46, radius: BorderRadius.circular(5)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(k.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  Text(k.kurzzeile,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kDim)),
                  Text(unten,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: kDim)),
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

  // ------------------------------------------------------------------ Auswahl-Blaetter

  Future<void> _sortierungWaehlen() async {
    final wahl = await showModalBottomSheet<KatalogSortierung>(
      context: context,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: RadioGroup<KatalogSortierung>(
          groupValue: _sortierung,
          onChanged: (v) => Navigator.pop(ctx, v),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Sortieren nach', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              for (final s in KatalogSortierung.values)
                RadioListTile<KatalogSortierung>(
                  value: s,
                  title: Text(s.label, style: const TextStyle(fontSize: 14)),
                  activeColor: kGold,
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (wahl != null && wahl != _sortierung) {
      setState(() => _sortierung = wahl);
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  Future<void> _setWaehlen() async {
    final codes = KartenKatalog.setCodes(u.katalog);
    final anzahl = <String, int>{};
    for (final k in u.katalog) {
      anzahl[k.setCode] = (anzahl[k.setCode] ?? 0) + 1;
      for (final s in k.produktSets) {
        if (s != k.setCode) anzahl[s] = (anzahl[s] ?? 0) + 1;
      }
    }
    final wahl = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _SetBlatt(codes: codes, anzahl: anzahl, u: u, gewaehlt: _filter.set),
    );
    if (wahl == null) return;
    _setzeFilter(wahl.isEmpty ? _filter.mit(setLoeschen: true) : _filter.mit(set: wahl));
  }

  Future<void> _filterOeffnen() async {
    final neu = await showModalBottomSheet<KatalogFilter>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) =>
          _FilterBlatt(start: _filter, seltenheiten: KartenKatalog.seltenheiten(u.katalog), spiel: u.spiel),
    );
    if (neu != null) _setzeFilter(neu);
  }
}

/// Set auswaehlen, bei langen Listen mit Suche - Magic hat ueber 700.
class _SetBlatt extends StatefulWidget {
  final List<String> codes;
  final Map<String, int> anzahl;
  final KartenUmgebung u;
  final String? gewaehlt;

  const _SetBlatt({required this.codes, required this.anzahl, required this.u, required this.gewaehlt});

  @override
  State<_SetBlatt> createState() => _SetBlattState();
}

class _SetBlattState extends State<_SetBlatt> {
  String _suche = '';

  @override
  Widget build(BuildContext context) {
    final w = _suche.trim().toLowerCase();
    String name(String code) => widget.u.setInfos[code]?.anzeigename ?? '';
    final codes = w.isEmpty
        ? widget.codes
        : [
            for (final c in widget.codes)
              if (c.toLowerCase().contains(w) || name(c).toLowerCase().contains(w)) c,
          ];
    final lang = widget.codes.length > 60;

    Widget zeile(String? code) {
      final an = widget.gewaehlt == code;
      return ListTile(
        dense: code != null,
        leading: Icon(an ? Icons.radio_button_checked : Icons.radio_button_unchecked,
            color: an ? kGold : kDim, size: 20),
        title: Text(code ?? 'Alle Sets',
            style: TextStyle(fontSize: 14, fontWeight: code == null ? FontWeight.normal : FontWeight.w600)),
        subtitle: code == null
            ? null
            : Text(name(code),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: kDim)),
        trailing: code == null
            ? null
            : Text('${widget.anzahl[code] ?? 0}', style: const TextStyle(fontSize: 12, color: kDim)),
        onTap: () => Navigator.pop(context, code ?? ''),
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Set', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              if (lang)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: TextField(
                    onChanged: (v) => setState(() => _suche = v),
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Set oder Kürzel suchen …',
                      prefixIcon: const Icon(Icons.search, size: 18, color: kDim),
                      filled: true,
                      fillColor: kRow,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: !lang,
                  itemCount: codes.length + 1,
                  itemBuilder: (_, i) => zeile(i == 0 ? null : codes[i - 1]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Filter im Blatt: erst sammeln, dann mit "Anwenden" uebernehmen.
class _FilterBlatt extends StatefulWidget {
  final KatalogFilter start;
  final List<String> seltenheiten;
  final Spiel spiel;

  const _FilterBlatt({required this.start, required this.seltenheiten, required this.spiel});

  @override
  State<_FilterBlatt> createState() => _FilterBlattState();
}

class _FilterBlattState extends State<_FilterBlatt> {
  late final Set<String> _seltenheiten = {...widget.start.seltenheiten};
  late final Set<String> _farben = {...widget.start.farben};
  late final Set<String> _typen = {...widget.start.typen};
  late MotivFilter _motive = widget.start.motive;
  late BesitzFilter _besitz = widget.start.besitz;
  late final TextEditingController _von = TextEditingController(text: _zahl(widget.start.preisVon));
  late final TextEditingController _bis = TextEditingController(text: _zahl(widget.start.preisBis));

  static String _zahl(double? v) => v == null ? '' : v.toStringAsFixed(2).replaceAll('.', ',');

  @override
  void dispose() {
    _von.dispose();
    _bis.dispose();
    super.dispose();
  }

  KatalogFilter get _ergebnis => KatalogFilter(
        suche: widget.start.suche,
        set: widget.start.set,
        seltenheiten: _seltenheiten,
        farben: _farben,
        typen: _typen,
        motive: _motive,
        besitz: _besitz,
        preisVon: euroLesen(_von.text),
        preisBis: euroLesen(_bis.text),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Filter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                _titel('Seltenheit'),
                _mehrfach(widget.seltenheiten, _seltenheiten, widget.spiel.seltenheitImFilter),
                _titel(widget.spiel.farbWort),
                _mehrfach(widget.spiel.farbNamen.keys.toList(), _farben, widget.spiel.farbName),
                _titel('Kartentyp'),
                _mehrfach(widget.spiel.typNamen.keys.toList(), _typen, widget.spiel.typName),
                _titel(widget.spiel.vieleAusgaben ? 'Ausgaben' : 'Motive'),
                _einfach<MotivFilter>(MotivFilterLabel.fuer(widget.spiel), _motive,
                    (m) => m.labelFuer(widget.spiel), (m) => setState(() => _motive = m)),
                _titel('Meine Sammlung'),
                _einfach<BesitzFilter>(BesitzFilter.values, _besitz, (b) => b.label, (b) => setState(() => _besitz = b)),
                _titel('Preis in Euro'),
                Row(
                  children: [
                    Expanded(child: _euroFeld(_von, 'von')),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('–')),
                    Expanded(child: _euroFeld(_bis, 'bis')),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context, widget.start.ohneFilter()),
                        child: const Text('Zurücksetzen'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(context, _ergebnis),
                        child: const Text('Anwenden'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _titel(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
      );

  Widget _mehrfach(List<String> werte, Set<String> gewaehlt, String Function(String) anzeige) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final w in werte)
            FilterChip(
              label: Text(anzeige(w), style: const TextStyle(fontSize: 12)),
              selected: gewaehlt.contains(w),
              showCheckmark: false,
              selectedColor: kGold,
              backgroundColor: kRow,
              side: BorderSide.none,
              labelStyle: TextStyle(color: gewaehlt.contains(w) ? const Color(0xFF241A00) : kDim),
              onSelected: (an) => setState(() => an ? gewaehlt.add(w) : gewaehlt.remove(w)),
            ),
        ],
      );

  /// Genau eine Wahl, als umbrechende Chips - Segmentknoepfe liefen bei grosser Schrift ueber.
  Widget _einfach<T>(List<T> werte, T gewaehlt, String Function(T) anzeige, void Function(T) waehlen) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final w in werte)
            ChoiceChip(
              label: Text(anzeige(w), style: const TextStyle(fontSize: 12)),
              selected: w == gewaehlt,
              showCheckmark: false,
              selectedColor: kAccent,
              backgroundColor: kRow,
              side: BorderSide.none,
              labelStyle: TextStyle(color: w == gewaehlt ? Colors.white : kDim),
              onSelected: (_) => waehlen(w),
            ),
        ],
      );

  Widget _euroFeld(TextEditingController c, String hinweis) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hinweis,
          suffixText: '€',
          filled: true,
          fillColor: kRow,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        ),
      );
}

/// Liest einen Euro-Betrag wie "1,50", "1.50" oder "2". Null, wenn leer oder unlesbar.
/// [mitVorzeichen] erlaubt "-0,50" (fuer Preisaenderungen).
double? euroLesen(String text, {bool mitVorzeichen = false}) {
  var t = text.trim().replaceAll('€', '').replaceAll(' ', '').replaceAll('−', '-');
  if (t.isEmpty) return null;
  // "1.234,56" -> "1234.56"; "1,5" -> "1.5"
  if (t.contains(',')) t = t.replaceAll('.', '').replaceAll(',', '.');
  final v = double.tryParse(t);
  if (v == null || v.isNaN || v.isInfinite) return null;
  if (!mitVorzeichen && v < 0) return null;
  return v;
}
