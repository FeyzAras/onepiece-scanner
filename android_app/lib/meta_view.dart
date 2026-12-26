import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cardmarket_link.dart';
import 'deck_details.dart';
import 'deck_model.dart';
import 'karten_katalog.dart';
import 'meta_model.dart';
import 'meta_ordnung.dart';
import 'widgets.dart';

enum MetaAnsicht { tierlist, decks, turniere }

/// Die Meta: Tierlist der Leader, Turnierdecks und Turniere - aus einer waehlbaren Quelle.
///
/// Oben stehen immer die Besten, egal was in der Sammlung liegt. "Karten vorhanden, dann
/// Rangliste" dreht das um: erst, was sich bauen laesst, und darin die Besten zuerst.
class MetaView extends StatefulWidget {
  final DeckData? decks;
  final MetaDaten? meta;
  final bool laedt;
  final VoidCallback onAktualisieren;
  final DeckKontext kontext;

  const MetaView({
    super.key,
    required this.decks,
    required this.meta,
    required this.laedt,
    required this.onAktualisieren,
    required this.kontext,
  });

  @override
  State<MetaView> createState() => _MetaViewState();
}

class _MetaViewState extends State<MetaView> {
  static const _quelleKey = 'meta_quelle';

  final TextEditingController _suche = TextEditingController();
  final ScrollController _scroll = ScrollController();

  MetaQuelle _quelle = MetaQuelle.limitless;
  MetaAnsicht _ansicht = MetaAnsicht.tierlist;

  /// Null = das neueste Set der Quelle.
  String? _set;

  /// Englisches oder japanisches Turnierformat der Decklisten.
  String _format = 'en';
  MetaSortierung _sortLeader = MetaSortierung.rangliste;
  MetaSortierung _sortDecks = MetaSortierung.rangliste;
  MetaFilter _filter = const MetaFilter();

  @override
  void initState() {
    super.initState();
    unawaited(_quelleLaden());
  }

  @override
  void dispose() {
    _suche.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _quelleLaden() async {
    try {
      final name = (await SharedPreferences.getInstance()).getString(_quelleKey);
      final q = MetaQuelle.values.where((q) => q.name == name).firstOrNull;
      if (mounted && q != null && q != _quelle) setState(() => _quelle = q);
    } catch (_) {
      // Dann gilt die Vorgabe
    }
  }

  void _aendern(VoidCallback fn) {
    setState(fn);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _quelleSetzen(MetaQuelle q) {
    if (q == _quelle) return;
    // Der Leader-Filter bleibt, ein aelteres Set nicht: Limitless kennt nur die neuesten
    _aendern(() {
      _quelle = q;
      _set = null;
    });
    unawaited(SharedPreferences.getInstance().then((p) => p.setString(_quelleKey, q.name)).catchError((_) => false));
  }

  // ---------------------------------------------------------------------- Daten

  /// Ranglisten der gewaehlten Quelle, neuestes Set zuerst.
  List<MetaRangliste> get _ranglisten => switch (_quelle) {
        MetaQuelle.limitless => widget.meta?.sets ?? const [],
        MetaQuelle.topdecks =>
          widget.decks?.ranglisten.where((r) => r.format == _format).toList() ?? const [],
      };

  String _nameVon(String id) => widget.kontext.karteVon(id)?.name ?? widget.meta?.namen[id] ?? id;

  @override
  Widget build(BuildContext context) {
    final ranglisten = _ranglisten;
    final rangliste = ranglisten.where((r) => r.set == _set).firstOrNull ?? ranglisten.firstOrNull;
    final zeilen = <Widget Function()>[() => _kopf(rangliste)];

    if (rangliste == null) {
      zeilen.add(_keineDaten);
    } else {
      final leader = leaderZeilen(
        rangliste,
        decks: widget.decks?.decks ?? const [],
        besitz: widget.kontext.besitz,
        karteVon: widget.kontext.karteVon,
        namen: widget.meta?.namen ?? const {},
      );
      final vorher = zeilen.length;
      switch (_ansicht) {
        case MetaAnsicht.tierlist:
          _tierlist(zeilen, rangliste, leader);
        case MetaAnsicht.decks:
          _decks(zeilen, rangliste, leader);
        case MetaAnsicht.turniere:
          _turniere(zeilen, rangliste);
      }
      if (zeilen.length == vorher) zeilen.add(_nichtsGefunden);
    }

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: zeilen.length,
      itemBuilder: (_, i) => i == 0 ? zeilen[0]() : Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: zeilen[i]()),
    );
  }

  Widget _keineDaten() => Padding(
        padding: const EdgeInsets.all(32),
        child: widget.laedt
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Text('Von ${_quelle.label} sind noch keine Daten geladen.',
                      textAlign: TextAlign.center, style: const TextStyle(color: kDim)),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: widget.onAktualisieren, child: const Text('Erneut versuchen')),
                ],
              ),
      );

  Widget _nichtsGefunden() => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Text('Nichts passt zu Suche und Filtern.', style: TextStyle(color: kDim)),
            if (!_filter.leer) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () {
                  _suche.clear();
                  _aendern(() => _filter = const MetaFilter());
                },
                child: const Text('Alles zurücksetzen'),
              ),
            ],
          ],
        ),
      );

  // ---------------------------------------------------------------------- Tierlist

  void _tierlist(List<Widget Function()> zeilen, MetaRangliste r, List<LeaderZeile> leader) {
    final liste = leaderOrdnen(leader, _filter, _sortLeader);
    String? gruppe;
    for (final z in liste) {
      final neu = switch (_sortLeader) {
        MetaSortierung.rangliste => z.meta.stufe ?? 'ohne',
        MetaSortierung.vorhanden => BesitzStufe.fuer(z.beste).name,
        _ => '',
      };
      if (neu != gruppe && neu.isNotEmpty) {
        zeilen.add(() => _sortLeader == MetaSortierung.vorhanden
            ? _gruppe(BesitzStufe.fuer(z.beste).label)
            : _stufenKopf(z.meta.stufe));
      }
      gruppe = neu;
      zeilen.add(() => _leaderZeile(r, z));
    }
  }

  Widget _gruppe(String text) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFD7DBE0))),
      );

  Widget _stufenKopf(String? stufe) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Row(
          children: [
            if (stufe != null) ...[StufenZeichen(stufe), const SizedBox(width: 8)],
            Expanded(
              child: Text(
                switch (stufe) {
                  'S' => 'Die stärksten Leader',
                  'A' => 'Sehr stark',
                  'B' => 'Solide',
                  'C' => 'Eher schwach',
                  'D' => 'Schwach',
                  _ => 'Ohne Rang · unter ${widget.meta?.minPartien ?? 30} Partien',
                },
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFD7DBE0)),
              ),
            ),
          ],
        ),
      );

  Widget _leaderZeile(MetaRangliste r, LeaderZeile z) {
    final m = z.meta;
    final limitless = r.quelle == MetaQuelle.limitless;
    final beste = z.beste;
    final quote = m.siegquote;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: kRow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => _leaderZeigen(r, z),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 9, 10, 9),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Column(
                    children: [
                      Text(z.rang == null ? '–' : '#${z.rang}',
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w800, color: z.rang == null ? kDim : Colors.white)),
                      if (m.stufe != null) ...[const SizedBox(height: 5), StufenZeichen(m.stufe!)],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                leaderBild(z.karte, 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(z.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            limitless ? (quote == null ? '–' : prozent(quote)) : '${m.punkte}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: kGold),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          FarbPunkte(z.karte?.colors ?? const []),
                          Expanded(
                            child: Text(m.leader,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: kDim)),
                          ),
                          Text(limitless ? '${m.partien} Partien' : 'Punkte',
                              style: const TextStyle(fontSize: 10.5, color: kDim)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          limitless ? '${prozent(m.anteil)} gespielt' : '${m.anzahl} Decks',
                          if (m.turniersiege > 0) '${m.turniersiege}× Sieger',
                          if (m.top8 > 0) '${m.top8}× Top 8',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: kDim),
                      ),
                      const SizedBox(height: 5),
                      if (beste == null)
                        const Text('keine Deckliste bekannt', style: TextStyle(fontSize: 10.5, color: kDim))
                      else
                        BesitzBalken(
                          besitz: beste,
                          text: 'du hast ${beste.owned} von ${beste.needed} Karten'
                              '${z.decksAusSet == null ? '' : ' (Liste aus ${z.decksAusSet})'}',
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _leaderZeigen(MetaRangliste r, LeaderZeile z) {
    final m = z.meta;
    final limitless = r.quelle == MetaQuelle.limitless;
    return zeigeListenBlatt(
      context,
      (ctx) => [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: z.karte == null ? null : () => FullScreenCard.show(ctx, z.karte!),
              child: leaderBild(z.karte, 92),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(z.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                  Text(m.leader, style: const TextStyle(fontSize: 12.5, color: kDim)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (m.stufe != null) ...[StufenZeichen(m.stufe!), const SizedBox(width: 8)],
                      Expanded(
                        child: Text(
                          z.rang == null ? 'Ohne Rang – zu wenige Partien' : 'Platz ${z.rang} in ${r.set}',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    limitless
                        ? '${m.siegquote == null ? 'keine Partien' : '${prozent(m.siegquote!)} Siegquote'} '
                            '(${m.siege} Siege, ${m.niederlagen} Niederlagen)\n'
                            '${m.anzahl}× gespielt, ${prozent(m.anteil)} aller Decks\n'
                            '${m.turniersiege} Turniersiege, ${m.top8}× unter den ersten 8'
                        : '${m.punkte} Punkte\n'
                            '${m.anzahl} veröffentlichte Decks, ${prozent(m.anteil)} aller Decks\n'
                            '${m.turniersiege} Turniersiege, ${m.top8}× unter den ersten 8',
                    style: const TextStyle(fontSize: 12.5, color: kDim, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (m.duelle.isNotEmpty) ...[
          _abschnitt('Gegen die häufigsten Gegner'),
          for (final d in m.duelle) _duellZeile(d),
        ],
        _abschnitt(z.decks.isEmpty
            ? 'Keine Deckliste bekannt'
            : 'Decklisten · ${z.decks.length}${z.decksAusSet == null ? '' : ' aus ${z.decksAusSet}'}'),
        if (z.decks.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('Beste Platzierung zuerst, von onepiecetopdecks.com',
                style: TextStyle(fontSize: 11, color: kDim)),
          ),
        for (final d in z.decks)
          DeckKachel(deck: d, besitz: DeckCoverage.von(d, widget.kontext.besitz), kontext: widget.kontext),
      ],
    );
  }

  Widget _abschnitt(String text) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
      );

  Widget _duellZeile(Duell d) {
    final partien = d.siege + d.niederlagen;
    final quote = partien == 0 ? 0.5 : d.siege / partien;
    // Die Farbe folgt der angezeigten Zahl, nicht dem ungerundeten Wert
    final rund = (quote * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          leaderBild(widget.kontext.karteVon(d.gegner), 26),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${_nameVon(d.gegner)} · ${d.gegner}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
          ),
          const SizedBox(width: 8),
          Text('${d.siege}:${d.niederlagen}', style: const TextStyle(fontSize: 12, color: kDim)),
          SizedBox(
            width: 52,
            child: Text(
              prozent(quote, stellen: 0),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                // Unter 10 Partien keine Farbe - die Zahl schwankt dann zu stark
                color: partien < 10
                    ? kDim
                    : rund >= 55
                        ? kOk
                        : rund <= 45
                            ? const Color(0xFFFF8A8A)
                            : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------- Decks

  void _decks(List<Widget Function()> zeilen, MetaRangliste r, List<LeaderZeile> leader) {
    final alle = (widget.decks?.decks ?? const <Deck>[]).where((d) => d.set == r.set && d.format == _format);
    final liste = decksOrdnen(alle, leader, _filter, _sortDecks,
        besitz: widget.kontext.besitz, karteVon: widget.kontext.karteVon);
    String? gruppe;
    for (final z in liste) {
      final neu = switch (_sortDecks) {
        MetaSortierung.vorhanden => BesitzStufe.fuer(z.besitz).label,
        MetaSortierung.neueste => tagAnzeige(z.deck.tag),
        _ => '${z.rang == null ? '' : '#${z.rang} · '}${z.leaderName} · ${z.deck.leaderId ?? '?'}',
      };
      if (neu != gruppe) zeilen.add(() => _gruppe(neu.isEmpty ? 'Ohne Datum' : neu));
      gruppe = neu;
      zeilen.add(() => DeckKachel(deck: z.deck, besitz: z.besitz, kontext: widget.kontext));
    }
  }

  // ---------------------------------------------------------------------- Turniere

  void _turniere(List<Widget Function()> zeilen, MetaRangliste r) {
    if (r.quelle == MetaQuelle.limitless) {
      for (final t in onlineTurniereFiltern(r.turnierListe, _filter, widget.kontext.karteVon)) {
        final erster = t.spitze.firstOrNull?.leader;
        zeilen.add(() => _turnierZeile(
              leader: erster,
              name: t.name,
              unten: '${tagAnzeige(t.tag)} · ${t.spieler} Spieler',
              onTap: () => _onlineTurnierZeigen(t),
            ));
      }
      return;
    }
    final decks = (widget.decks?.decks ?? const <Deck>[]).where((d) => d.set == r.set && d.format == _format);
    for (final t in turniereFiltern(turniereAus(decks), _filter, widget.kontext.karteVon)) {
      zeilen.add(() => _turnierZeile(
            leader: t.decks.first.leaderId,
            name: [t.name, if ((t.veranstalter ?? '').isNotEmpty) t.veranstalter!].join(' · '),
            unten: [
              tagAnzeige(t.tag),
              if ((t.region ?? '').isNotEmpty) t.region!,
              t.decks.length == 1 ? '1 Deck' : '${t.decks.length} Decks',
            ].join(' · '),
            onTap: () => zeigeListenBlatt(
              context,
              (_) => [
                Text(t.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(height: 4),
                Text(
                  [tagAnzeige(t.tag), t.veranstalter, t.region].where((x) => x != null && x.isNotEmpty).join(' · '),
                  style: const TextStyle(fontSize: 12, color: kDim),
                ),
                const SizedBox(height: 14),
                for (final d in t.decks)
                  DeckKachel(deck: d, besitz: DeckCoverage.von(d, widget.kontext.besitz), kontext: widget.kontext),
              ],
            ),
          ));
    }
  }

  Widget _turnierZeile({required String? leader, required String name, required String unten, required VoidCallback onTap}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: kRow,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Row(
                children: [
                  leaderBild(leader == null ? null : widget.kontext.karteVon(leader), 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                        Text(unten,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: kDim)),
                        if (leader != null)
                          Text('Bestes Deck: ${_nameVon(leader)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, color: kGold)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: kDim, size: 20),
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> _onlineTurnierZeigen(MetaTurnier t) => zeigeListenBlatt(
        context,
        (ctx) => [
          Text(t.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 4),
          Text('${tagAnzeige(t.tag)} · ${t.spieler} Spieler', style: const TextStyle(fontSize: 12, color: kDim)),
          const SizedBox(height: 14),
          for (final p in t.spitze)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text('${p.platz}.', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  ),
                  leaderBild(widget.kontext.karteVon(p.leader), 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_nameVon(p.leader),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        Text(p.leader, style: const TextStyle(fontSize: 11, color: kDim)),
                      ],
                    ),
                  ),
                  Text('${p.siege}–${p.niederlagen}', style: const TextStyle(fontSize: 13, color: kDim)),
                ],
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => seiteOeffnen(ctx, t.url),
            icon: const Icon(Icons.open_in_new, size: 17),
            label: const Text('Alle Ergebnisse auf Limitless'),
          ),
        ],
      );

  // ---------------------------------------------------------------------- Kopf

  Widget _kopf(MetaRangliste? r) {
    final sort = _ansicht == MetaAnsicht.decks ? _sortDecks : _sortLeader;
    final leader = _filter.leader;
    return Container(
      color: kSurface,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      margin: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _quellenFeld(),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<MetaAnsicht>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(value: MetaAnsicht.tierlist, label: Text('Tierlist')),
                ButtonSegment(value: MetaAnsicht.decks, label: Text('Decks')),
                ButtonSegment(value: MetaAnsicht.turniere, label: Text('Turniere')),
              ],
              selected: {_ansicht},
              onSelectionChanged: (s) => _aendern(() => _ansicht = s.first),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _suche,
            onChanged: (v) => setState(() => _filter = _filter.mit(suche: v.trim())),
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: switch (_ansicht) {
                MetaAnsicht.tierlist => 'Leader suchen …',
                MetaAnsicht.decks => 'Leader, Deck oder Spieler suchen …',
                MetaAnsicht.turniere => 'Turnier suchen …',
              },
              hintStyle: const TextStyle(color: kDim, fontSize: 14),
              prefixIcon: const Icon(Icons.search, size: 19, color: kDim),
              suffixIcon: _filter.suche.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Suche leeren',
                      icon: const Icon(Icons.close, size: 18, color: kDim),
                      onPressed: () {
                        _suche.clear();
                        setState(() => _filter = _filter.mit(suche: ''));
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
          Wrap(
            runSpacing: 8,
            children: [
              if (_ansicht != MetaAnsicht.turniere)
                _knopf(Icons.sort, sort.kurz, sort != MetaSortierung.rangliste, _sortierungWaehlen, 'Sortieren'),
              _knopf(Icons.layers_outlined, r?.set ?? 'Set', _set != null, _setWaehlen, 'Set wählen',
                  onLoeschen: _set == null ? null : () => _aendern(() => _set = null)),
              if (_quelle == MetaQuelle.topdecks || _ansicht == MetaAnsicht.decks)
                _knopf(Icons.language, _format == 'en' ? 'Englisch' : 'Japanisch', _format != 'en',
                    () => _aendern(() => _format = _format == 'en' ? 'jp' : 'en'), 'Zwischen englischen und japanischen Turnieren wechseln'),
              _knopf(Icons.person_outline, leader == null ? 'Leader' : _nameVon(leader), leader != null, () => _leaderWaehlen(r),
                  'Nur einen Leader zeigen',
                  onLoeschen: leader == null ? null : () => _aendern(() => _filter = _filter.mit(leaderLoeschen: true))),
              _knopf(Icons.tune, _filter.anzahl == 0 ? 'Filter' : 'Filter · ${_filter.anzahl}', _filter.anzahl > 0,
                  _filterOeffnen, 'Farbe und eigene Karten'),
            ],
          ),
          if (r != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(_info(r), style: const TextStyle(fontSize: 11, color: kDim, height: 1.35)),
                ),
                IconButton(
                  onPressed: _erklaeren,
                  tooltip: 'Wie die Rangliste entsteht',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.info_outline, size: 18, color: kDim),
                ),
                IconButton(
                  onPressed: widget.laedt ? null : widget.onAktualisieren,
                  tooltip: 'Aktualisieren',
                  visualDensity: VisualDensity.compact,
                  icon: widget.laedt
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh, size: 19, color: kDim),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _info(MetaRangliste r) {
    final stand = r.quelle == MetaQuelle.limitless ? widget.meta?.stand : widget.decks?.updatedAt;
    return [
      '${r.set}: ${r.turniere} Turniere, ${r.teilnehmer} ${r.quelle == MetaQuelle.limitless ? 'Spieler' : 'Decks'}',
      '${tagAnzeige(r.von, kurz: true)} bis ${tagAnzeige(r.bis, kurz: true)}',
      if (stand != null && stand.isNotEmpty) 'Stand ${tagAnzeige(stand)}',
      if (_ansicht == MetaAnsicht.decks && r.quelle == MetaQuelle.limitless) 'Decklisten von onepiecetopdecks.com',
    ].join(' · ');
  }

  Widget _quellenFeld() => Material(
        color: kRow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: _quelleWaehlen,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.public, size: 19, color: kGold),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Quelle: ${_quelle.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                      Text(_quelle.beschreibung,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: kDim)),
                    ],
                  ),
                ),
                const Icon(Icons.expand_more, color: kDim),
              ],
            ),
          ),
        ),
      );

  Widget _knopf(IconData icon, String text, bool aktiv, VoidCallback onTap, String tooltip, {VoidCallback? onLoeschen}) {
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
          // Eng gesetzt, damit alle Knoepfe auch bei 360 dp in eine Zeile passen
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          labelPadding: const EdgeInsets.only(left: 3, right: 4),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: onTap,
          onDeleted: onLoeschen,
          deleteIcon: Icon(Icons.close, size: 14, color: vorne),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------- Auswahl-Blaetter

  Future<T?> _blatt<T>(String titel, List<Widget> Function(BuildContext ctx) inhalt) => showModalBottomSheet<T>(
        context: context,
        backgroundColor: kSurface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(top: 16, bottom: 10),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Text(titel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
                ...inhalt(ctx),
              ],
            ),
          ),
        ),
      );

  Widget _wahl({
    required String titel,
    String? unten,
    required bool gewaehlt,
    required VoidCallback onTap,
    Widget? vorne,
    Widget? hinten,
  }) =>
      ListTile(
        dense: true,
        leading: vorne ??
            Icon(gewaehlt ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 20, color: gewaehlt ? kGold : kDim),
        title: Text(titel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: gewaehlt ? kGold : Colors.white)),
        subtitle: unten == null ? null : Text(unten, style: const TextStyle(fontSize: 11.5, color: kDim)),
        trailing: hinten,
        onTap: onTap,
      );

  Future<void> _quelleWaehlen() async {
    final set = _ranglisten.where((r) => r.set == _set).firstOrNull?.set ?? _ranglisten.firstOrNull?.set ?? '';
    final wahl = await _blatt<MetaQuelle>(
      'Von welcher Seite?',
      (ctx) => [
        for (final q in MetaQuelle.values)
          _wahl(titel: q.label, unten: q.beschreibung, gewaehlt: q == _quelle, onTap: () => Navigator.pop(ctx, q)),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 2),
          child: Text('Im Browser ansehen', style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Diese Seiten geben ihre Daten nicht an Apps weiter. Sie öffnen sich über der App, „Zurück" führt wieder hierher.',
              style: TextStyle(fontSize: 11.5, color: kDim, height: 1.4)),
        ),
        for (final s in metaSeiten)
          ListTile(
            dense: true,
            leading: const Icon(Icons.open_in_new, size: 19, color: kDim),
            title: Text(s.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: Text(s.beschreibung, style: const TextStyle(fontSize: 11.5, color: kDim)),
            onTap: () => seiteOeffnen(ctx, s.url(set)),
          ),
      ],
    );
    if (wahl != null) _quelleSetzen(wahl);
  }

  Future<void> _sortierungWaehlen() async {
    final decks = _ansicht == MetaAnsicht.decks;
    final jetzt = decks ? _sortDecks : _sortLeader;
    final wahl = await _blatt<MetaSortierung>(
      'Sortieren nach',
      (ctx) => [
        for (final s in decks ? MetaSortierung.fuerDecks : MetaSortierung.fuerLeader)
          _wahl(titel: s.label, gewaehlt: s == jetzt, onTap: () => Navigator.pop(ctx, s)),
      ],
    );
    if (wahl != null) _aendern(() => decks ? _sortDecks = wahl : _sortLeader = wahl);
  }

  Future<void> _setWaehlen() async {
    final liste = _ranglisten;
    final jetzt = _set ?? liste.firstOrNull?.set;
    final wahl = await _blatt<String>(
      'Set',
      (ctx) => [
        for (final (i, r) in liste.indexed)
          _wahl(
            titel: i == 0 ? '${r.set} · aktuell' : r.set,
            unten: '${r.turniere} Turniere · ${tagAnzeige(r.von)} bis ${tagAnzeige(r.bis)}',
            gewaehlt: r.set == jetzt,
            onTap: () => Navigator.pop(ctx, r.set),
          ),
      ],
    );
    if (wahl != null) _aendern(() => _set = wahl == liste.first.set ? null : wahl);
  }

  Future<void> _leaderWaehlen(MetaRangliste? r) async {
    if (r == null) return;
    final wahl = await _blatt<String>(
      'Leader',
      (ctx) => [
        _wahl(titel: 'Alle Leader', gewaehlt: _filter.leader == null, onTap: () => Navigator.pop(ctx, '')),
        for (final z in r.zeilen)
          _wahl(
            titel: _nameVon(z.leader),
            unten: '${z.leader}${r.rang[z.leader] == null ? '' : ' · Platz ${r.rang[z.leader]}'}',
            gewaehlt: z.leader == _filter.leader,
            vorne: leaderBild(widget.kontext.karteVon(z.leader), 30),
            onTap: () => Navigator.pop(ctx, z.leader),
          ),
      ],
    );
    if (wahl == null) return;
    _aendern(() => _filter = wahl.isEmpty ? _filter.mit(leaderLoeschen: true) : _filter.mit(leader: wahl));
  }

  Future<void> _filterOeffnen() async {
    var neu = _filter;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setze) {
          Widget chip(String text, bool an, VoidCallback onTap) => FilterChip(
                label: Text(text, style: const TextStyle(fontSize: 12)),
                selected: an,
                showCheckmark: false,
                selectedColor: kGold,
                backgroundColor: kRow,
                side: BorderSide.none,
                labelStyle: TextStyle(color: an ? const Color(0xFF241A00) : kDim),
                onSelected: (_) => setze(onTap),
              );
          const klein = TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600);
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Filter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 14),
                  const Text('Farbe des Leaders', style: klein),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final f in KartenKatalog.farbNamen.entries)
                        chip(f.value, neu.farben.contains(f.key), () {
                          final farben = {...neu.farben};
                          if (!farben.remove(f.key)) farben.add(f.key);
                          neu = neu.mit(farben: farben);
                        }),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Karten in deiner Sammlung', style: klein),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final b in MetaBesitz.values)
                        chip(b.label, neu.besitz == b, () => neu = neu.mit(besitz: b)),
                    ],
                  ),
                  if (_ansicht == MetaAnsicht.turniere)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text('Gilt für Tierlist und Decks, nicht für Turniere.',
                          style: TextStyle(fontSize: 11, color: kDim)),
                    ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () {
                            neu = neu.mit(farben: const {}, besitz: MetaBesitz.alle);
                            Navigator.pop(ctx, true);
                          },
                          child: const Text('Zurücksetzen'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Anwenden')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (ok == true) _aendern(() => _filter = neu);
  }

  Future<void> _erklaeren() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: kSurface,
          title: Text('Rangliste von ${_quelle.label}'),
          content: SingleChildScrollView(
            child: Text(
              switch (_quelle) {
                MetaQuelle.limitless =>
                  'Grundlage sind Online-Turniere auf Limitless ab 16 Spielern. Von ihnen ist jede Partie bekannt, '
                      'auch die verlorenen.\n\n'
                      'Der Rang folgt der Siegquote. Freilose, Unentschieden und Partien gegen den gleichen Leader zählen nicht. '
                      'Bei wenigen Partien zieht die Rechnung die Quote zur Mitte. Deshalb kann ein Leader mit '
                      '56 % aus 40 Partien hinter einem mit 54 % aus 700 stehen. '
                      'Unter ${widget.meta?.minPartien ?? 30} Partien gibt es keinen Rang.\n\n'
                      'Die Stufen S bis D legt diese App fest: S ab 54 %, A ab 51,5 %, B ab 49 %, C ab 46,5 % (nach dieser Rechnung).',
                MetaQuelle.topdecks =>
                  'Grundlage sind die Decks, die onepiecetopdecks.com von Turnieren vor Ort veröffentlicht. '
                      'Das sind nur die guten Plätze, eine Siegquote lässt sich daraus nicht berechnen.\n\n'
                      'Der Rang folgt Punkten: 10 für den Sieg, 7 für Platz 2, 5 bis Platz 4, 3 bis Platz 8, 2 bis Platz 16, '
                      'sonst 1. Turniere ab 100 Spielern zählen doppelt, ab 500 und Regionals dreifach.\n\n'
                      'Die Stufen S bis D legt diese App nach dem Anteil an allen Punkten fest: S ab 10 %, A ab 5 %, B ab 2,5 %, C ab 1 %.',
              },
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Schließen'))],
        ),
      );
}

/// Buchstabe der Stufe, je besser desto kraeftiger - ein Farbton, damit die Reihenfolge auch
/// ohne Farbsehen stimmt. Der Buchstabe steht immer dabei.
class StufenZeichen extends StatelessWidget {
  final String stufe;
  const StufenZeichen(this.stufe, {super.key});

  @override
  Widget build(BuildContext context) {
    final (hinten, vorne) = switch (stufe) {
      'S' => (kGold, const Color(0xFF241A00)),
      'A' => (const Color(0xFFC08A08), const Color(0xFF1A1300)),
      'B' => (const Color(0xFF7A5B14), Colors.white),
      'C' => (const Color(0xFF4B4026), Colors.white),
      _ => (kChip, const Color(0xFFD7DBE0)),
    };
    return Container(
      width: 24,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: hinten, borderRadius: BorderRadius.circular(6)),
      child: Text(stufe,
          textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: vorne)),
    );
  }
}

/// Farben eines Leaders als Punkte, mit den Namen fuer Vorleseprogramme.
class FarbPunkte extends StatelessWidget {
  final List<String> farben;
  const FarbPunkte(this.farben, {super.key});

  static const _werte = {
    'Red': Color(0xFFE5484D),
    'Green': Color(0xFF30A46C),
    'Blue': Color(0xFF3E8EF7),
    'Purple': Color(0xFF9B6BDF),
    'Black': Color(0xFF11141A),
    'Yellow': Color(0xFFF5D90A),
  };

  @override
  Widget build(BuildContext context) => Semantics(
        label: farben.map((f) => KartenKatalog.farbNamen[f] ?? f).join(' und '),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in farben)
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: _werte[f] ?? kChip,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF6B7280), width: 0.8),
                ),
              ),
          ],
        ),
      );
}
