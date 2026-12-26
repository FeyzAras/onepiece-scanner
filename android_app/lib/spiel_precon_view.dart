import 'package:flutter/material.dart';

import 'auswahl_teile.dart';
import 'druck_karte.dart';
import 'meta_ordnung.dart';
import 'meta_view.dart';
import 'spiel_deck_teile.dart';
import 'spiel_decks.dart';
import 'spiel_meta.dart';
import 'spiel_meta_ordnung.dart';
import 'widgets.dart';

/// Precons mit dem Katalog verbunden. Einmal je Katalog gebaut - die Listen aufzuloesen
/// kostet bei 750 Decks spuerbar Zeit und passiert deshalb erst bei Bedarf.
class PreconRegal {
  final SpielKatalog katalog;
  final List<Precon> precons;

  /// Zeile der Commander-Rangliste je Spielkarte.
  final Map<String, MetaZeile> quoten;

  PreconRegal(this.katalog, this.precons, this.quoten);

  final Map<Precon, ListenAbgleich> _listen = Map.identity();

  ListenAbgleich liste(Precon p) => _listen.putIfAbsent(
      p, () => ListenAbgleich.von(katalog, karten: p.karten, seite: p.seite, kommandeure: p.kommandeure));

  /// Der erste Commander, ohne die ganze Liste aufzuloesen.
  DruckKarte? kommandeur(Precon p) =>
      p.kommandeure.isEmpty ? null : ListenAbgleich.druck(katalog, p.kommandeure.first);

  MetaZeile? quote(Precon p) => quoten[kommandeur(p)?.gruppe];

  List<Precon> mit(DruckKarte k) => [
        for (final p in precons)
          if (p.kommandeure.any((id) => katalog.karte(id)?.gruppe == k.gruppe)) p,
      ];

  /// Arten nach Zahl der Decks, Commander zuerst.
  List<({String art, int anzahl})> get arten {
    final n = <String, int>{};
    for (final p in precons) {
      n[p.art] = (n[p.art] ?? 0) + 1;
    }
    return [for (final e in n.entries) (art: e.key, anzahl: e.value)]
      ..sort((a, b) => (b.art == 'Commander' ? 1 << 20 : b.anzahl) - (a.art == 'Commander' ? 1 << 20 : a.anzahl));
  }

  List<Precon> ordnen({
    String? art,
    String suche = '',
    required PreconSortierung sortierung,
    required SpielDeckUmgebung umgebung,
  }) {
    final woerter = falte(suche).split(' ').where((w) => w.isNotEmpty).toList();
    bool passt(Precon p) {
      if (art != null && p.art != art) return false;
      if (woerter.isEmpty) return true;
      final text = '${falte(p.name)} ${p.set.toLowerCase()} ${falte(katalog.jeCode[p.set]?.name ?? '')} '
          '${kommandeur(p)?.karte.suchName ?? ''}';
      return woerter.every(text.contains);
    }

    final liste = precons.where(passt).toList();
    int neueste(Precon a, Precon b) {
      final c = b.datum.compareTo(a.datum);
      return c != 0 ? c : a.name.compareTo(b.name);
    }

    void nachWert(double Function(Precon p) wert) {
      final w = {for (final p in liste) p: wert(p)};
      liste.sort((a, b) {
        final c = w[b]!.compareTo(w[a]!);
        return c != 0 ? c : neueste(a, b);
      });
    }

    switch (sortierung) {
      case PreconSortierung.neueste:
        liste.sort(neueste);
      case PreconSortierung.name:
        liste.sort((a, b) => a.name.compareTo(b.name));
      case PreconSortierung.quote:
        nachWert((p) => quote(p)?.quote ?? -1);
      case PreconSortierung.wert:
        nachWert((p) => umgebung.wert(this.liste(p)));
      case PreconSortierung.vorhanden:
        nachWert((p) {
          final b = this.liste(p).besitz(umgebung.besitz);
          return b.braucht == 0 ? 0 : b.hat / b.braucht;
        });
    }
    return liste;
  }
}

/// Fertig gekaufte Magic-Decks mit Inhalt, Wert und dem, was davon in der Sammlung liegt.
class SpielPreconView extends StatefulWidget {
  final SpielDeckUmgebung umgebung;

  /// Null, solange die Liste nicht geladen ist.
  final PreconRegal? regal;
  final void Function(Precon precon) zeigen;

  const SpielPreconView({super.key, required this.umgebung, required this.regal, required this.zeigen});

  @override
  State<SpielPreconView> createState() => _SpielPreconViewState();
}

class _SpielPreconViewState extends State<SpielPreconView> {
  final TextEditingController _suche = TextEditingController();
  final ScrollController _scroll = ScrollController();

  String? _art = 'Commander';
  PreconSortierung _sortierung = PreconSortierung.neueste;

  Object? _fuer;
  List<Precon> _liste = const [];

  SpielDeckUmgebung get u => widget.umgebung;

  @override
  void dispose() {
    _suche.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _aendern(VoidCallback fn) {
    setState(fn);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final regal = widget.regal;
    if (regal == null) {
      return Center(
        child: u.laedt
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Die Precon-Decks sind noch nicht geladen.', style: TextStyle(color: kDim)),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: u.onAktualisieren, child: const Text('Erneut versuchen')),
                ],
              ),
      );
    }
    final fuer = (regal, _art, _suche.text, _sortierung, u.besitzStand);
    if (fuer != _fuer) {
      _fuer = fuer;
      _liste = regal.ordnen(art: _art, suche: _suche.text, sortierung: _sortierung, umgebung: u);
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: _liste.isEmpty ? 2 : _liste.length + 1,
      itemBuilder: (_, i) => i == 0
          ? _kopf(regal)
          : _liste.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Kein Deck passt zur Suche.', textAlign: TextAlign.center, style: TextStyle(color: kDim)),
                )
              : Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _kachel(regal, _liste[i - 1])),
    );
  }

  Widget _kopf(PreconRegal regal) => Container(
        color: kSurface,
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        margin: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SuchFeld(controller: _suche, hinweis: 'Deck, Commander oder Set suchen …', onChanged: (_) => _aendern(() {})),
            const SizedBox(height: 8),
            Wrap(
              runSpacing: 8,
              children: [
                FilterKnopf(Icons.sort, _sortierung.kurz,
                    aktiv: _sortierung != PreconSortierung.neueste, onTap: _sortierungWaehlen, tooltip: 'Sortieren'),
                FilterKnopf(Icons.inventory_2_outlined, _art ?? 'Alle Arten',
                    aktiv: _art != 'Commander', onTap: () => _artWaehlen(regal), tooltip: 'Art des Decks'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${_liste.length} Decks'
              '${_sortierung == PreconSortierung.quote ? ' · Siegquote des Commanders in allen Decks mit ihm, nicht nur im Precon (Playgroup.gg)' : ''}',
              style: const TextStyle(fontSize: 11, color: kDim, height: 1.35),
            ),
          ],
        ),
      );

  Widget _kachel(PreconRegal regal, Precon p) {
    final liste = regal.liste(p);
    final wert = u.wert(liste), quote = regal.quote(p);
    return SpielDeckKachel(
      umgebung: u,
      bild: regal.kommandeur(p) ?? deckBild(u.katalog, p.name, liste),
      titel: p.name,
      unten: [
        ?regal.kommandeur(p)?.name,
        '${u.katalog.jeCode[p.set]?.name ?? p.set} · ${p.datum.length >= 4 ? p.datum.substring(0, 4) : ''}',
      ].join('\n'),
      liste: liste,
      hinten: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (wert > 0) Text(formatEuro(wert), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
          if (quote?.stufe != null) ...[const SizedBox(height: 5), StufenZeichen(quote!.stufe!)],
          if (quote?.quote != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(prozent(quote!.quote!), style: const TextStyle(fontSize: 11, color: kGold)),
            ),
        ],
      ),
      onTap: () => widget.zeigen(p),
    );
  }

  Future<void> _sortierungWaehlen() async {
    final wahl = await zeigeWahlBlatt<PreconSortierung>(
      context,
      'Sortieren nach',
      (ctx) => [
        for (final s in PreconSortierung.values)
          WahlZeile(titel: s.label, gewaehlt: s == _sortierung, onTap: () => Navigator.pop(ctx, s)),
      ],
    );
    if (wahl != null) _aendern(() => _sortierung = wahl);
  }

  Future<void> _artWaehlen(PreconRegal regal) async {
    final wahl = await zeigeWahlBlatt<String>(
      context,
      'Art des Decks',
      (ctx) => [
        WahlZeile(titel: 'Alle Arten', unten: '${regal.precons.length} Decks', gewaehlt: _art == null, onTap: () => Navigator.pop(ctx, '')),
        for (final a in regal.arten)
          WahlZeile(titel: a.art, unten: '${a.anzahl} Decks', gewaehlt: a.art == _art, onTap: () => Navigator.pop(ctx, a.art)),
      ],
    );
    if (wahl != null) _aendern(() => _art = wahl.isEmpty ? null : wahl);
  }
}

/// Das Blatt eines Precons.
Future<void> zeigePrecon(
  BuildContext context,
  SpielDeckUmgebung u,
  PreconRegal regal,
  Precon p, {
  required DeckUebernahme uebernehmen,
}) {
  final quote = regal.quote(p);
  final commander = p.kommandeure.isNotEmpty;
  return zeigeSpielDeck(
    context,
    u,
    name: p.name,
    unten: '${p.art} · ${u.katalog.jeCode[p.set]?.name ?? p.set} · ${tagAnzeige(p.datum)}',
    liste: regal.liste(p),
    // Aeltere Precons sind heute in keinem anderen Format sicher erlaubt als dem weitesten
    format: commander ? 'commander' : 'legacy',
    uebernehmen: uebernehmen,
    zusatz: [
      if (quote?.quote != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            children: [
              if (quote!.stufe != null) ...[StufenZeichen(quote.stufe!), const SizedBox(width: 10)],
              Expanded(
                child: Text(
                  '${prozent(quote.quote!)} Siegquote des Commanders aus ${quote.partien} Partien. '
                  'Gezählt sind alle Decks mit ihm, nicht nur dieses Precon.',
                  style: const TextStyle(fontSize: 12, color: kDim, height: 1.4),
                ),
              ),
            ],
          ),
        ),
    ],
    link: quote?.url == null ? null : (name: 'Commander auf Playgroup.gg', url: quote!.url!),
  );
}
