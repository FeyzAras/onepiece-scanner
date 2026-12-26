import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auswahl_teile.dart';
import 'cardmarket_link.dart';
import 'deck_details.dart';
import 'deck_model.dart';
import 'druck_karte.dart';
import 'meta_ordnung.dart';
import 'meta_view.dart';
import 'spiel.dart';
import 'spiel_deck_teile.dart';
import 'spiel_decks.dart';
import 'spiel_meta.dart';
import 'spiel_meta_ordnung.dart';
import 'widgets.dart';

/// Ranglisten eines Spiels: je Format eine Tierlist, dazu Decklisten und der Abgleich mit der
/// Sammlung. Welche Formate und Quellen es gibt, steht in den Daten.
class SpielMetaView extends StatefulWidget {
  final SpielDeckUmgebung umgebung;
  final DeckUebernahme uebernehmen;

  /// Precons mit diesem Commander, fuer die Verweise im Commander-Blatt.
  final List<Precon> Function(DruckKarte kommandeur) preconsMit;
  final void Function(Precon precon) preconZeigen;

  const SpielMetaView({
    super.key,
    required this.umgebung,
    required this.uebernehmen,
    required this.preconsMit,
    required this.preconZeigen,
  });

  @override
  State<SpielMetaView> createState() => _SpielMetaViewState();
}

class _SpielMetaViewState extends State<SpielMetaView> {
  final TextEditingController _suche = TextEditingController();
  final ScrollController _scroll = ScrollController();

  String? _format;
  String? _zeit;
  SpielMetaSortierung _sortierung = SpielMetaSortierung.rangliste;
  SpielMetaFilter _filter = const SpielMetaFilter();

  SpielMetaTafel? _tafelJetzt;
  ({Object tafel, Object filter, SpielMetaSortierung sort, int stand})? _zeilenFuer;
  List<SpielMetaZeile> _zeilen = const [];

  SpielDeckUmgebung get u => widget.umgebung;
  Spiel get spiel => u.spiel;
  String get _formatKey => 'meta_format${spiel.bereich}';

  @override
  void initState() {
    super.initState();
    unawaited(_formatLaden());
  }

  @override
  void dispose() {
    _suche.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _formatLaden() async {
    try {
      final id = (await SharedPreferences.getInstance()).getString(_formatKey);
      if (mounted && id != null && _format == null) setState(() => _format = id);
    } catch (_) {
      // Dann gilt das erste Format
    }
  }

  void _aendern(VoidCallback fn) {
    setState(fn);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _formatSetzen(String id) {
    if (id == _tabelle?.formatId) return;
    _aendern(() {
      _format = id;
      _filter = _filter.mit(farben: const {}, gruppe: () => null);
      if (!SpielMetaSortierung.fuer(_tabelle!.art).contains(_sortierung)) _sortierung = SpielMetaSortierung.rangliste;
    });
    unawaited(SharedPreferences.getInstance().then((p) => p.setString(_formatKey, id)).catchError((_) => false));
  }

  // ---------------------------------------------------------------------- Daten

  MetaTabelle? get _tabelle {
    final meta = u.meta;
    if (meta == null || meta.tabellen.isEmpty) return null;
    final imFormat = meta.zuFormat(_format ?? '');
    final liste = imFormat.isEmpty ? meta.zuFormat(meta.tabellen.first.formatId) : imFormat;
    return liste.where((t) => t.zeitId == _zeit).firstOrNull ?? liste.first;
  }

  SpielMetaTafel _tafel(MetaTabelle t) {
    final alt = _tafelJetzt;
    if (alt != null && identical(alt.tabelle, t) && identical(alt.katalog, u.katalog)) return alt;
    return _tafelJetzt = SpielMetaTafel(u.katalog, u.meta!, t);
  }

  List<SpielMetaZeile> _geordnet(SpielMetaTafel tafel) {
    final fuer = (tafel: tafel as Object, filter: _filter as Object, sort: _sortierung, stand: u.besitzStand);
    if (fuer != _zeilenFuer) {
      _zeilen = tafel.zeilen(_filter, _sortierung, besitzVon: u.besitz);
      _zeilenFuer = fuer;
    }
    return _zeilen;
  }

  @override
  Widget build(BuildContext context) {
    final t = _tabelle;
    if (t == null) return _ohneRangliste();
    final tafel = _tafel(t);
    final zeilen = <Widget Function()>[() => _kopf(t)];
    String? gruppe;
    for (final z in _geordnet(tafel)) {
      final neu = switch (_sortierung) {
        SpielMetaSortierung.rangliste => z.meta.stufe ?? 'ohne',
        SpielMetaSortierung.vorhanden => _besitzText(t, tafel.besitz(z.meta, u.besitz)),
        _ => '',
      };
      if (neu != gruppe && neu.isNotEmpty) {
        final stufe = z.meta.stufe;
        zeilen.add(() => _sortierung == SpielMetaSortierung.vorhanden ? _gruppenKopf(neu) : _stufenKopf(t, stufe));
      }
      gruppe = neu;
      zeilen.add(() => _zeile(tafel, z));
    }
    if (zeilen.length == 1) zeilen.add(_nichtsGefunden);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: zeilen.length,
      itemBuilder: (_, i) =>
          i == 0 ? zeilen[0]() : Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: zeilen[i]()),
    );
  }

  static String _besitzText(MetaTabelle t, DeckCoverage? c) => t.art == MetaArt.commander
      ? (c != null && c.owned > 0 ? 'Commander in deiner Sammlung' : 'Commander fehlt dir noch')
      : BesitzStufe.fuer(c).label;

  /// Kein Format mit Rangliste: noch nicht geladen, oder es gibt keine freie Quelle.
  Widget _ohneRangliste() {
    if (u.meta == null && u.laedt) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 18, 8, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(
            u.meta == null
                ? 'Die Ranglisten sind noch nicht geladen.'
                : 'Für ${spiel.kurz} gibt es keine Quelle, die ihre Rangliste an Apps weitergibt. '
                    'Diese Seiten öffnen sich über der App, „Zurück" führt wieder hierher.',
            style: const TextStyle(fontSize: 13, color: kDim, height: 1.45),
          ),
        ),
        if (u.meta == null)
          Center(child: FilledButton(onPressed: u.onAktualisieren, child: const Text('Erneut versuchen'))),
        for (final l in spiel.metaLinks)
          LinkZeile(name: l.name, was: l.was, onTap: () => seiteOeffnen(context, l.url, name: l.name)),
      ],
    );
  }

  Widget _nichtsGefunden() => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Text('Nichts passt zu Suche und Filtern.', style: TextStyle(color: kDim)),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                _suche.clear();
                _aendern(() => _filter = const SpielMetaFilter());
              },
              child: const Text('Alles zurücksetzen'),
            ),
          ],
        ),
      );

  // ---------------------------------------------------------------------- Zeilen

  Widget _gruppenKopf(String text) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFD7DBE0))),
      );

  Widget _stufenKopf(MetaTabelle t, String? stufe) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Row(
          children: [
            if (stufe != null) ...[StufenZeichen(stufe), const SizedBox(width: 8)],
            Expanded(
              child: Text(
                switch ((stufe, t.art)) {
                  ('S', MetaArt.anteil) => 'Am häufigsten vorn',
                  ('S', _) => t.kommandeur ? 'Die stärksten Commander' : 'Die stärksten Decks',
                  ('A', _) => 'Sehr stark',
                  ('B', _) => 'Solide',
                  ('C', MetaArt.anteil) => 'Selten vorn',
                  ('C', _) => 'Eher schwach',
                  ('D', MetaArt.anteil) => 'Sehr selten vorn',
                  ('D', _) => 'Schwach',
                  _ => 'Ohne Rang${t.minPartien > 0 ? ' · unter ${t.minPartien} Partien' : ''}',
                },
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFD7DBE0)),
              ),
            ),
          ],
        ),
      );

  static const _gruppenNamen = {'AGGRO': 'Aggro', 'CONTROL': 'Control', 'COMBO': 'Combo'};

  static String _tausend(int n) => n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');

  Widget _zeile(SpielMetaTafel tafel, SpielMetaZeile z) {
    final t = tafel.tabelle, m = z.meta;
    final kommandeur = tafel.kommandeur(m);
    final besitz = tafel.besitz(m, u.besitz);
    final (wert, wertWort) = switch (t.art) {
      MetaArt.anteil => (m.anteil == null ? '–' : prozent(m.anteil!), 'der Decks'),
      _ => (m.quote == null ? '–' : prozent(m.quote!), '${_tausend(m.partien)} Partien'),
    };
    final unten = switch (t.art) {
      MetaArt.anteil => [?_gruppenNamen[m.gruppe]],
      MetaArt.commander => [
          if (m.spieler != null) '${_tausend(m.spieler!)} Spieler',
          if (m.elo != null) 'Elo ${m.elo}',
        ],
      MetaArt.quote => [
          if (m.anteil != null) '${prozent(m.anteil!)} gespielt',
          if (m.turniersiege > 0) '${m.turniersiege}× Sieger',
        ],
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: kRow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => _zeigen(tafel, z),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 9, 10, 9),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(z.rang == null ? '–' : '#${z.rang}',
                            style: TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w800, color: z.rang == null ? kDim : Colors.white)),
                      ),
                      if (m.stufe != null) ...[const SizedBox(height: 5), StufenZeichen(m.stufe!)],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                leaderBild(tafel.bild(m), 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                          const SizedBox(width: 8),
                          Text(wert, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: kGold)),
                        ],
                      ),
                      Row(
                        children: [
                          if (kommandeur != null) SpielFarbPunkte(spiel, kommandeur.karte.identitaet),
                          Expanded(
                            child: Text(unten.join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: kDim)),
                          ),
                          const SizedBox(width: 6),
                          Text(wertWort, style: const TextStyle(fontSize: 10.5, color: kDim)),
                        ],
                      ),
                      const SizedBox(height: 5),
                      if (z.decks.isNotEmpty)
                        BesitzBalken(besitz: besitz!, text: 'du hast ${besitz.owned} von ${besitz.needed} Karten')
                      else if (kommandeur != null)
                        Row(
                          children: [
                            Icon(besitz!.owned > 0 ? Icons.check_circle : Icons.radio_button_unchecked,
                                size: 13, color: besitz.owned > 0 ? kOk : kDim),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                  besitz.owned > 0 ? 'Commander in deiner Sammlung' : 'Commander nicht in deiner Sammlung',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10.5, color: kDim)),
                            ),
                          ],
                        )
                      else
                        const Text('keine Deckliste geladen', style: TextStyle(fontSize: 10.5, color: kDim)),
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

  Future<void> _zeigen(SpielMetaTafel tafel, SpielMetaZeile z) {
    final t = tafel.tabelle, m = z.meta;
    final bild = tafel.bild(m), kommandeur = tafel.kommandeur(m);
    final herkunft = u.meta?.herkunft(t.quelle);
    final format = DeckFormat.ausMeta(spiel, t.formatId);
    final precons = kommandeur == null ? const <Precon>[] : widget.preconsMit(kommandeur);
    final text = switch (t.art) {
      MetaArt.anteil => '${m.anteil == null ? '' : '${prozent(m.anteil!)} der vorn platzierten Decks'}\n'
          '${[?_gruppenNamen[m.gruppe], t.zeitName].join(' · ')}',
      MetaArt.commander => '${m.quote == null ? 'keine Siegquote' : '${prozent(m.quote!)} Siegquote'} '
          'aus ${_tausend(m.partien)} Partien\n'
          '${[if (m.spieler != null) '${_tausend(m.spieler!)} Spieler mit diesem Commander', if (m.elo != null) 'Elo ${m.elo}'].join(' · ')}'
          '${t.mittel == null ? '' : '\nDurchschnitt aller Commander: ${prozent(t.mittel!)}'}',
      MetaArt.quote => '${m.quote == null ? 'keine Partien' : '${prozent(m.quote!)} Siegquote'} '
          '(${m.siege} Siege, ${m.niederlagen} Niederlagen)\n'
          '${m.anzahl}× gespielt${m.anteil == null ? '' : ', ${prozent(m.anteil!)} aller Decks'}\n'
          '${m.turniersiege} Turniersiege',
    };
    return zeigeListenBlatt(
      context,
      (ctx) => [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: bild == null ? null : () => FullScreenCard.show(ctx, bild),
              child: leaderBild(bild, 92),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                  if (kommandeur != null) ...[
                    if (kommandeur.nameDe != null)
                      Text(kommandeur.nameDe!, style: const TextStyle(fontSize: 12.5, color: kDim)),
                    const SizedBox(height: 4),
                    SpielFarbPunkte(spiel, kommandeur.karte.identitaet),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (m.stufe != null) ...[StufenZeichen(m.stufe!), const SizedBox(width: 8)],
                      Expanded(
                        child: Text(
                          z.rang == null ? 'Ohne Rang' : 'Platz ${z.rang} in ${t.formatName}',
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(text, style: const TextStyle(fontSize: 12.5, color: kDim, height: 1.5)),
                ],
              ),
            ),
          ],
        ),
        if (kommandeur != null && SpielRegeln.darfAnfuehren(kommandeur.karte, spiel)) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () => widget.uebernehmen(
                  '${kommandeur.name}-Deck', format, (leaderId: kommandeur.id, partnerId: null, karten: const {})),
              icon: const Icon(Icons.construction_outlined, size: 18),
              label: const Text('Deck mit diesem Commander bauen'),
            ),
          ),
          if (u.besitz(kommandeur) == 0)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => u.aufWunschliste({kommandeur.id: 1}),
                icon: const Icon(Icons.star_border, size: 18),
                label: const Text('Commander auf die Wunschliste'),
              ),
            ),
        ],
        if (m.url != null)
          Center(
            child: TextButton.icon(
              onPressed: () => seiteOeffnen(ctx, m.url!, name: herkunft?.name ?? 'Seite'),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text('Mehr auf ${herkunft?.name ?? 'der Seite der Quelle'}'),
            ),
          ),
        if (precons.isNotEmpty) ...[
          BlattAbschnitt(precons.length == 1 ? 'Fertiges Deck mit diesem Commander' : 'Fertige Decks mit diesem Commander'),
          for (final p in precons)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(p.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: Text('${u.katalog.jeCode[p.set]?.name ?? p.set} · ${tagAnzeige(p.datum)}',
                  style: const TextStyle(fontSize: 11.5, color: kDim)),
              trailing: const Icon(Icons.chevron_right, color: kDim, size: 20),
              onTap: () => widget.preconZeigen(p),
            ),
        ],
        if (m.duelle.isNotEmpty) ...[
          const BlattAbschnitt('Gegen die häufigsten Gegner'),
          for (final d in m.duelle) _duellZeile(d),
        ],
        if (t.art != MetaArt.commander) ...[
          BlattAbschnitt(z.decks.isEmpty ? 'Keine Deckliste geladen' : 'Decklisten · ${z.decks.length}'),
          if (z.decks.isEmpty && m.url != null)
            const Text('Auf der Seite der Quelle stehen die Listen zu diesem Deck.',
                style: TextStyle(fontSize: 12, color: kDim)),
          for (final d in z.decks) _deckKachel(tafel, z, d, format),
        ],
      ],
    );
  }

  Widget _deckKachel(SpielMetaTafel tafel, SpielMetaZeile z, TurnierDeck d, String? format) {
    final liste = tafel.liste(d);
    final platz = int.tryParse(d.platz) == null ? d.platz : 'Platz ${d.platz}';
    final unten = [
      if (d.platz.isNotEmpty) '$platz${d.spieler > 0 ? ' von ${d.spieler}' : ''}',
      if (d.datum.isNotEmpty) tagAnzeige(d.datum),
    ].join(' · ');
    return SpielDeckKachel(
      umgebung: u,
      bild: liste.kommandeure.firstOrNull ?? tafel.bild(z.meta),
      titel: d.turnier,
      unten: unten,
      liste: liste,
      onTap: () => zeigeSpielDeck(
        context,
        u,
        name: z.meta.name,
        unten: '${d.turnier}${unten.isEmpty ? '' : '\n$unten'}',
        liste: liste,
        format: format,
        uebernehmen: widget.uebernehmen,
        link: d.url == null
            ? null
            : (name: 'Auf ${u.meta?.herkunft(tafel.tabelle.quelle)?.name ?? 'der Turnierseite'} ansehen', url: d.url!),
      ),
    );
  }

  Widget _duellZeile(({String gegner, int siege, int niederlagen}) d) {
    final partien = d.siege + d.niederlagen;
    final quote = partien == 0 ? 0.5 : d.siege / partien;
    // Die Farbe folgt der angezeigten Zahl, nicht dem ungerundeten Wert
    final rund = (quote * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(d.gegner, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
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

  // ---------------------------------------------------------------------- Kopf

  Widget _kopf(MetaTabelle t) {
    final meta = u.meta!;
    final formate = meta.formate;
    final zeiten = meta.zuFormat(t.formatId);
    final alter = t.alter(DateTime.now()) ?? 0;
    return Container(
      color: kSurface,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      margin: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _quellenFeld(t),
          if (formate.length > 1) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final f in formate)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterWahl(f.name, an: f.id == t.formatId, onTap: () => _formatSetzen(f.id)),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          SuchFeld(
            controller: _suche,
            hinweis: t.kommandeur ? 'Commander suchen …' : 'Deck suchen …',
            onChanged: (v) => setState(() => _filter = _filter.mit(suche: v.trim())),
          ),
          const SizedBox(height: 8),
          Wrap(
            runSpacing: 8,
            children: [
              FilterKnopf(Icons.sort, _sortierung.kurz,
                  aktiv: _sortierung != SpielMetaSortierung.rangliste,
                  onTap: () => _sortierungWaehlen(t),
                  tooltip: 'Sortieren'),
              if (zeiten.length > 1)
                FilterKnopf(Icons.date_range, t.zeitName,
                    aktiv: t.zeitId != zeiten.first.zeitId, onTap: () => _zeitWaehlen(t, zeiten), tooltip: 'Zeitraum wählen'),
              if (t.art == MetaArt.commander)
                FilterKnopf(Icons.groups_outlined, 'ab ${_tausend(_filter.minPartien)} Partien',
                    aktiv: _filter.minPartien != SpielMetaFilter.standardPartien,
                    onTap: _partienWaehlen,
                    tooltip: 'Wie oft ein Commander gespielt sein muss'),
              FilterKnopf(Icons.tune, _filter.anzahl == 0 ? 'Filter' : 'Filter · ${_filter.anzahl}',
                  aktiv: _filter.anzahl > 0, onTap: () => _filterOeffnen(t), tooltip: 'Farbe und eigene Karten'),
            ],
          ),
          const SizedBox(height: 6),
          if (alter > 90)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'Die neuesten freien Turnierdaten sind vom ${tagAnzeige(t.bis)}. Aktuellere Tierlists findest du '
                'oben unter „Quelle" im Browser.',
                style: const TextStyle(fontSize: 11.5, color: kGold, height: 1.35),
              ),
            ),
          Row(
            children: [
              Expanded(child: Text(_info(t), style: const TextStyle(fontSize: 11, color: kDim, height: 1.35))),
              IconButton(
                onPressed: () => _erklaeren(t),
                tooltip: 'Wie die Rangliste entsteht',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.info_outline, size: 18, color: kDim),
              ),
              IconButton(
                onPressed: u.laedt ? null : u.onAktualisieren,
                tooltip: 'Aktualisieren',
                visualDensity: VisualDensity.compact,
                icon: u.laedt
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh, size: 19, color: kDim),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _info(MetaTabelle t) => [
        if (t.zahl > 0)
          t.art == MetaArt.commander
              ? '${_tausend(t.zahl)} Partien'
              : '${_tausend(t.zahl)} Decks${t.turniere > 0 ? ' aus ${t.turniere} Turnieren' : ''}',
        if (t.mittel != null) 'Durchschnitt ${prozent(t.mittel!)}',
        if (t.von.isNotEmpty && t.bis.isNotEmpty)
          '${tagAnzeige(t.von)} bis ${tagAnzeige(t.bis)}'
        else if (t.bis.isNotEmpty)
          'bis ${tagAnzeige(t.bis)}',
        if (u.meta!.stand.isNotEmpty) 'Stand ${tagAnzeige(u.meta!.stand)}',
      ].join(' · ');

  Widget _quellenFeld(MetaTabelle t) {
    final h = u.meta?.herkunft(t.quelle);
    return Material(
      color: kRow,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _seitenZeigen(t),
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
                    Text('Quelle: ${h?.name ?? t.quelle}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    Text([_artText(t.art), if (h?.lizenz != null) h!.lizenz!].join(' · '),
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
  }

  static String _artText(MetaArt art) => switch (art) {
        MetaArt.anteil => 'Anteil an den vorn platzierten Turnierdecks',
        MetaArt.commander => 'Siegquote aus privaten Runden',
        MetaArt.quote => 'Siegquote aus Online-Turnieren',
      };

  // ---------------------------------------------------------------------- Auswahl-Blaetter

  /// Quellen in der App und Seiten im Browser.
  Future<void> _seitenZeigen(MetaTabelle t) async {
    final meta = u.meta!;
    final wahl = await zeigeWahlBlatt<String>(
      context,
      'Von welcher Seite?',
      (ctx) => [
        for (final q in meta.quellen)
          if (meta.tabellen.where((x) => x.quelle == q.id).firstOrNull case final erste?)
            WahlZeile(
              titel: q.name,
              unten: '${_artText(erste.art)} · '
                  '${{for (final x in meta.tabellen) if (x.quelle == q.id) x.formatName}.join(', ')}',
              gewaehlt: q.id == t.quelle,
              onTap: () => Navigator.pop(ctx, erste.formatId),
            ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 2),
          child: Text('Im Browser ansehen', style: TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600)),
        ),
        for (final l in spiel.metaLinks)
          LinkZeile(name: l.name, was: l.was, onTap: () => seiteOeffnen(ctx, l.url, name: l.name)),
      ],
    );
    if (wahl != null && mounted) _formatSetzen(wahl);
  }

  Future<void> _sortierungWaehlen(MetaTabelle t) async {
    final wahl = await zeigeWahlBlatt<SpielMetaSortierung>(
      context,
      'Sortieren nach',
      (ctx) => [
        for (final s in SpielMetaSortierung.fuer(t.art))
          WahlZeile(titel: s.label, gewaehlt: s == _sortierung, onTap: () => Navigator.pop(ctx, s)),
      ],
    );
    if (wahl != null) _aendern(() => _sortierung = wahl);
  }

  Future<void> _zeitWaehlen(MetaTabelle t, List<MetaTabelle> zeiten) async {
    final wahl = await zeigeWahlBlatt<String>(
      context,
      'Zeitraum',
      (ctx) => [
        for (final z in zeiten)
          WahlZeile(
            titel: z.zeitName,
            unten: z.zahl > 0 ? '${_tausend(z.zahl)} Decks' : null,
            gewaehlt: z.zeitId == t.zeitId,
            onTap: () => Navigator.pop(ctx, z.zeitId),
          ),
      ],
    );
    if (wahl != null) _aendern(() => _zeit = wahl);
  }

  Future<void> _partienWaehlen() async {
    final wahl = await zeigeWahlBlatt<int>(
      context,
      'Wie oft gespielt?',
      (ctx) => [
        for (final n in SpielMetaFilter.partienStufen)
          WahlZeile(
            titel: 'ab ${_tausend(n)} Partien',
            unten: switch (n) {
              100 => 'Auch Exoten – die Siegquote schwankt dort stark',
              500 => 'Vorgabe',
              2000 => 'Nur bekannte Commander',
              _ => 'Nur die meistgespielten',
            },
            gewaehlt: n == _filter.minPartien,
            onTap: () => Navigator.pop(ctx, n),
          ),
      ],
    );
    if (wahl != null) _aendern(() => _filter = _filter.mit(minPartien: wahl));
  }

  Future<void> _filterOeffnen(MetaTabelle t) async {
    var neu = _filter;
    final gruppen = {for (final z in t.zeilen) ?z.gruppe}.where(_gruppenNamen.containsKey).toList()..sort();
    const klein = TextStyle(fontSize: 12.5, color: kDim, fontWeight: FontWeight.w600);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: kSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setze) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Filter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                if (t.kommandeur) ...[
                  const SizedBox(height: 14),
                  const Text('Farbidentität enthält', style: klein),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final f in spiel.farbNamen.entries)
                        FilterWahl(f.value, an: neu.farben.contains(f.key), onTap: () {
                          final farben = {...neu.farben};
                          if (!farben.remove(f.key)) {
                            // Farblos schliesst jede Farbe aus
                            f.key == Spiel.farblos ? farben.clear() : farben.remove(Spiel.farblos);
                            farben.add(f.key);
                          }
                          setze(() => neu = neu.mit(farben: farben));
                        }),
                    ],
                  ),
                ],
                if (gruppen.length > 1) ...[
                  const SizedBox(height: 16),
                  const Text('Art des Decks', style: klein),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final g in gruppen)
                        FilterWahl(_gruppenNamen[g]!,
                            an: neu.gruppe == g,
                            onTap: () => setze(() => neu = neu.mit(gruppe: () => neu.gruppe == g ? null : g))),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Text(t.art == MetaArt.commander ? 'Commander in deiner Sammlung' : 'Karten in deiner Sammlung', style: klein),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final b in t.art == MetaArt.commander ? const [MetaBesitz.alle, MetaBesitz.komplett] : MetaBesitz.values)
                      FilterWahl(t.art == MetaArt.commander && b == MetaBesitz.komplett ? 'Vorhanden' : b.label,
                          an: neu.besitz == b, onTap: () => setze(() => neu = neu.mit(besitz: b))),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () {
                          neu = neu.mit(farben: const {}, besitz: MetaBesitz.alle, gruppe: () => null);
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('Zurücksetzen'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Anwenden'))),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) _aendern(() => _filter = neu);
  }

  Future<void> _erklaeren(MetaTabelle t) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: kSurface,
          title: Text(t.formatName),
          content: SingleChildScrollView(
            child: Text(
              switch (t.art) {
                MetaArt.anteil =>
                  'Grundlage sind die Decks, die ${u.meta?.herkunft(t.quelle)?.name ?? 'die Quelle'} von Turnieren '
                      'veröffentlicht. Das sind die vorderen Plätze, eine Siegquote lässt sich daraus nicht berechnen.\n\n'
                      'Der Rang folgt dem Anteil: Wie viele der vorn platzierten Decks sind von diesem Typ? '
                      'Ein hoher Anteil heißt stark und beliebt zugleich.\n\n'
                      'Die Stufen S bis D legt diese App nach dem Anteil fest.',
                MetaArt.commander =>
                  'Grundlage sind private Commander-Runden, die Spieler bei '
                      '${u.meta?.herkunft(t.quelle)?.name ?? 'der Quelle'} eintragen. Zu viert gewinnt im Schnitt '
                      'etwa jeder Vierte; hier liegt der Durchschnitt bei ${prozent(t.mittel ?? 0.25)}, weil auch '
                      'kleinere Runden zählen.\n\n'
                      'Der Rang folgt der Siegquote. Bei wenigen Partien zieht die Rechnung sie zur Mitte. Die Quote '
                      'gilt für alle Decks mit diesem Commander, vom Precon bis zum teuren Eigenbau.\n\n'
                      'Voreingestellt sind Commander ab ${SpielMetaFilter.standardPartien} Partien. Die Stufen S bis D '
                      'legt diese App fest.',
                MetaArt.quote =>
                  'Grundlage sind Online-Turniere auf ${u.meta?.herkunft(t.quelle)?.name ?? 'der Quelle'}. Von ihnen '
                      'ist jede Partie bekannt, auch die verlorenen.\n\n'
                      'Der Rang folgt der Siegquote. Bei wenigen Partien zieht die Rechnung sie zur Mitte. '
                      '${t.minPartien > 0 ? 'Unter ${t.minPartien} Partien gibt es keinen Rang.' : ''}\n\n'
                      'Die Stufen S bis D legt diese App fest.',
              },
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Schließen'))],
        ),
      );
}
